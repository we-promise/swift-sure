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
    // The tab bar also exposes Plan. Only the menu contains the launch choices.
    let option = app.collectionViews.buttons[destination]
    XCTAssertTrue(option.wait(for: \.isHittable, toEqual: true, timeout: 5))
    option.tap()
    expectation(for: NSPredicate(format: "value == %@", destination), evaluatedWith: setting)
    waitForExpectations(timeout: 5)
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
    XCTAssertTrue(app.staticTexts["Receipt saved"].exists)
    let details = app.staticTexts["receipt-saved-details"]
    XCTAssertTrue(details.waitForExistence(timeout: 5))
    XCTAssertTrue(details.label.contains("Blue Bottle Coffee"))
    XCTAssertTrue(details.label.contains("$6.50"))
    XCTAssertFalse(details.label.contains("Saved"))
    XCTAssertFalse(app.staticTexts["Find it in More → Receipts."].exists)
    XCTAssertTrue(another.isHittable)
    XCTAssertTrue(app.buttons["Done"].isHittable)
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

  func testSavedReceiptKeepsBothActionsVisibleAtLargeTextSizes() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "receipts-shortcut"
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
    app.launch()
    let shutter = app.buttons["Capture sample receipt"]
    XCTAssertTrue(shutter.waitForExistence(timeout: 8))
    shutter.tap()
    let another = app.buttons["Scan another"]
    let done = app.buttons["Done"]
    XCTAssertTrue(another.waitForExistence(timeout: 5))
    XCTAssertTrue(another.isHittable)
    XCTAssertTrue(done.isHittable)
    XCTAssertGreaterThanOrEqual(done.frame.minY, another.frame.maxY)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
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
    XCTAssertTrue(app.buttons["receipt-filter-all"].waitForExistence(timeout: 5))
  }

  func testLargeInboxFiltersAndSearch() throws {
    let app = launch("receipts-library")
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    let all = app.buttons["receipt-filter-all"]
    XCTAssertTrue(all.waitForExistence(timeout: 8))
    XCTAssertTrue(all.isSelected)
    let first = app.buttons.matching(identifier: "receipt-row").firstMatch
    XCTAssertTrue(first.waitForExistence(timeout: 5))
    XCTAssertTrue(first.label.contains("Blue Bottle Coffee"))
    XCTAssertTrue(first.label.contains("18 matches"))
    let rows = app.buttons.matching(identifier: "receipt-row")
    XCTAssertTrue(rows.element(boundBy: 1).label.contains("Unmatched"))
    XCTAssertTrue(rows.element(boundBy: 2).label.contains("Review"))
    XCTAssertTrue(rows.element(boundBy: 3).label.contains("Filed"))
    app.buttons["receipt-filter-unmatched"].tap()
    XCTAssertTrue(app.staticTexts["5 receipts"].waitForExistence(timeout: 5))
    XCTAssertTrue(first.label.contains("days ago"))
    app.buttons["receipt-filter-filed"].tap()
    XCTAssertTrue(first.label.contains("Sure Checking"))
    XCTAssertTrue(rows.element(boundBy: 1).label.contains("No link"))
    app.buttons["Search"].tap()
    let field = app.textFields["search-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.typeText("Whole Foods")
    XCTAssertTrue(first.label.contains("Whole Foods"))
    app.buttons["Cancel"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["1,272 receipts"].waitForExistence(timeout: 5))
    app.buttons["receipt-filter-review"].tap()
    XCTAssertTrue(app.staticTexts["7 receipts"].waitForExistence(timeout: 5))
    XCTAssertTrue(first.label.contains("Blue Bottle Coffee"))
    XCTAssertTrue(first.label.contains("9.25"))
    XCTAssertTrue(first.label.contains("Sure Checking"))
    XCTAssertTrue(rows.element(boundBy: 1).label.contains("Visa Platinum"))
    XCTAssertTrue(rows.element(boundBy: 4).label.contains("3 matches"))
    app.descendants(matching: .any)["receipt-sort"].firstMatch.tap()
    app.buttons["Highest amount"].tap()
    XCTAssertTrue(first.label.contains("Whole Foods"))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
  }

  func testActivityOpensReviewAndDismissMovesReceiptToUnmatched() {
    let app = launch()
    app.tabBars.buttons["Activity"].tap()
    let review = app.buttons["review-receipts"]
    XCTAssertTrue(review.waitForExistence(timeout: 8))
    XCTAssertEqual(review.label, "1 receipt ready to review")
    review.tap()
    let filter = app.buttons["receipt-filter-review"]
    XCTAssertTrue(filter.waitForExistence(timeout: 5))
    XCTAssertTrue(filter.isSelected)
    app.buttons["receipt-row"].tap()
    app.buttons["Receipt actions"].tap()
    app.buttons["Dismiss suggestion"].tap()
    XCTAssertTrue(app.staticTexts["No matches to review."].waitForExistence(timeout: 5))
    app.buttons["receipt-filter-unmatched"].tap()
    XCTAssertTrue(app.buttons["receipt-row"].waitForExistence(timeout: 5))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(app.buttons["Add"].waitForExistence(timeout: 5))
    XCTAssertFalse(review.exists)
  }

  func testRepeatedPurchasesRequireAChoiceAndKeepOneReviewPerReceipt() throws {
    let app = launch("receipts-library")
    app.tabBars.buttons["Activity"].tap()
    let review = app.buttons["review-receipts"]
    XCTAssertTrue(review.wait(for: \.label, toEqual: "7 receipts ready to review", timeout: 8))
    review.tap()
    let coffee = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "receipt-row", "18 matches")).firstMatch
    XCTAssertTrue(coffee.waitForExistence(timeout: 5))
    if !coffee.isHittable { app.scrollViews.firstMatch.swipeUp() }
    coffee.tap()
    let confirm = app.buttons["Confirm match"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertFalse(confirm.isEnabled)
    XCTAssertTrue(app.staticTexts["18 possible matches"].exists)
    let choices = app.buttons.matching(identifier: "receipt-suggestion")
    XCTAssertEqual(choices.count, 3)
    let second = choices.element(boundBy: 1)
    XCTAssertTrue(second.label.contains("Visa Platinum"))
    second.tap()
    XCTAssertTrue(second.isSelected)
    XCTAssertTrue(confirm.isEnabled)
    app.buttons["See all 18 matches"].tap()
    XCTAssertTrue(app.staticTexts["18 transactions"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Thursday, Feb 15"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    app.buttons["All expenses"].tap()
    XCTAssertTrue(app.staticTexts["27 transactions"].waitForExistence(timeout: 5))
    app.buttons["Suggested"].tap()
    XCTAssertTrue(app.staticTexts["18 transactions"].waitForExistence(timeout: 5))
    app.descendants(matching: .any)["receipt-account"].firstMatch.tap()
    app.buttons["Visa Platinum"].tap()
    XCTAssertTrue(app.staticTexts["9 transactions"].waitForExistence(timeout: 5))
    app.buttons["Search"].tap()
    let field = app.textFields["search-field"]
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.typeText("Feb 10")
    XCTAssertTrue(app.staticTexts["1 transaction"].waitForExistence(timeout: 5))
    let choice = app.buttons["receipt-picker-charge"]
    XCTAssertTrue(choice.label.contains("Visa Platinum"))
    XCTAssertTrue(choice.label.contains("Feb 10"))
    choice.tap()
    XCTAssertTrue(app.staticTexts["Selected transaction"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Visa Platinum · Feb 10, 2024"].exists)
    confirm.tap()
    XCTAssertTrue(app.staticTexts["6 receipts"].waitForExistence(timeout: 5))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(review.wait(for: \.label, toEqual: "6 receipts ready to review", timeout: 5))
  }

  func testUnmatchedReceiptCanUseAllExpensesAndResetAChoice() {
    let app = launch("receipts-library")
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    app.buttons["receipt-filter-unmatched"].tap()
    app.buttons.matching(identifier: "receipt-row").firstMatch.tap()
    let choose = app.buttons["Choose a transaction"]
    XCTAssertTrue(choose.waitForExistence(timeout: 5))
    choose.tap()
    XCTAssertTrue(app.staticTexts["27 transactions"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Suggested"].exists)
    app.buttons.matching(identifier: "receipt-picker-charge").firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Selected transaction"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Confirm match"].isEnabled)
    app.buttons["Reset"].tap()
    XCTAssertTrue(choose.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Confirm match"].exists)
    app.buttons["Receipt actions"].tap()
    app.buttons["File without linking"].tap()
    XCTAssertTrue(app.staticTexts["4 receipts"].waitForExistence(timeout: 5))
  }

  func testBulkDismissalCanBeCancelledBeforeMovingToUnmatched() {
    let app = launch("receipts-library")
    app.buttons["Receipts, Scans, photos and PDFs"].tap()
    app.buttons.matching(identifier: "receipt-row").firstMatch.tap()
    let actions = app.buttons["Receipt actions"]
    let dismiss = app.buttons["Dismiss all 18 suggestions"]
    actions.tap()
    dismiss.tap()
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["See all 18 matches"].waitForExistence(timeout: 5))
    actions.tap()
    dismiss.tap()
    app.buttons["Dismiss all"].tap()
    app.buttons["receipt-filter-unmatched"].tap()
    XCTAssertTrue(app.staticTexts["6 receipts"].waitForExistence(timeout: 5))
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
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "View original")).firstMatch.exists)
    app.buttons["File without linking"].tap()
    XCTAssertTrue(app.buttons["receipt-filter-filed"].waitForExistence(timeout: 5))
    app.buttons["receipt-filter-filed"].tap()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
  }

  func testReviewRequiresConfirmationAndLinksFromTransaction() throws {
    let app = launch()
    let receipts = app.buttons["Receipts, Scans, photos and PDFs"]
    XCTAssertTrue(receipts.waitForExistence(timeout: 8))
    receipts.tap()
    XCTAssertTrue(app.buttons["receipt-filter-all"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Scan receipt"].exists)
    XCTAssertTrue(app.buttons["Import receipt"].exists)
    let sample = app.buttons["receipt-row"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "receipt-row", "Review"))
      .firstMatch.waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    sample.tap()
    XCTAssertTrue(app.staticTexts["Suggested match"].waitForExistence(timeout: 5))
    let original = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "View original")).firstMatch
    XCTAssertTrue(original.exists)
    original.tap()
    XCTAssertTrue(app.navigationBars["Original receipt"].waitForExistence(timeout: 5))
    app.navigationBars.buttons.element(boundBy: 0).tap()
    let confirm = app.buttons["Confirm match"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    XCTAssertTrue(confirm.isEnabled)
    app.buttons["Find another transaction"].tap()
    XCTAssertTrue(app.navigationBars["Choose transaction"].waitForExistence(timeout: 5))
    app.buttons["Cancel"].tap()
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    confirm.tap()
    XCTAssertTrue(app.buttons["receipt-filter-all"].waitForExistence(timeout: 5))
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    XCTAssertTrue(sample.label.contains("Filed"))
    app.tabBars.buttons["Activity"].tap()
    app.buttons["Blue Bottle Coffee, Food & Drink, -$6.50"].tap()
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    XCTAssertTrue(app.buttons["Return to inbox"].waitForExistence(timeout: 5))
    app.buttons["Return to inbox"].tap()
    app.tabBars.buttons["More"].tap()
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()
    app.buttons["Receipt actions"].tap()
    app.buttons["Delete receipt"].tap()
    app.buttons["Cancel"].tap()
    XCTAssertTrue(app.buttons["Receipt actions"].waitForExistence(timeout: 5))
    app.buttons["Receipt actions"].tap()
    app.buttons["Delete receipt"].tap()
    app.buttons["Delete"].tap()
    XCTAssertTrue(app.staticTexts["Scan a receipt or import a photo or PDF."].waitForExistence(timeout: 5))
  }
}
