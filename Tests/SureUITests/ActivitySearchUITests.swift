import XCTest

final class ActivitySearchUITests: XCTestCase {
  @MainActor
  func testSearchOpensFromTheToolbarAndFiltersTheList() {
    continueAfterFailure = false
    let app = launchActivity()
    let coffee = app.staticTexts["Blue Bottle Coffee"]
    let groceries = app.staticTexts["Whole Foods"]
    XCTAssertTrue(coffee.waitForExistence(timeout: 10))
    XCTAssertTrue(groceries.exists)

    // Search is a button with the screen's other actions, not a bar that is
    // always on screen.
    let field = app.textFields["search-field"]
    XCTAssertFalse(field.exists)
    app.buttons["Search"].firstMatch.tap()
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    field.typeText("coffee")
    XCTAssertTrue(groceries.waitForNonExistence(timeout: 5))
    XCTAssertTrue(coffee.exists)
    XCTAssertTrue(app.staticTexts["Philz Coffee"].exists)

    app.buttons["Cancel"].tap()
    XCTAssertTrue(field.waitForNonExistence(timeout: 5))
    XCTAssertTrue(groceries.waitForExistence(timeout: 5))
  }

  @MainActor
  func testFilterIsAToolbarMenu() {
    continueAfterFailure = false
    let app = launchActivity()
    let groceries = app.staticTexts["Whole Foods"]
    XCTAssertTrue(groceries.waitForExistence(timeout: 10))

    app.buttons["Filter"].firstMatch.tap()
    app.buttons["Income"].tap()
    XCTAssertTrue(groceries.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Payroll"].exists)
  }

  @MainActor
  func testATransactionOpensItsDetailAndLeadsToOthersLikeIt() {
    continueAfterFailure = false
    let app = launchActivity()
    let row = app.buttons["Blue Bottle Coffee, Food & Drink, -$6.50"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    // The first row is already selected in split view. A compact push removes it.
    let embedded = row.isSelected
    row.tap()

    let notes = app.staticTexts["With Sam"]
    XCTAssertTrue(notes.waitForExistence(timeout: 5))
    if embedded {
      XCTAssertTrue(row.isSelected)
      XCTAssertLessThan(row.frame.maxX, notes.frame.minX)
    } else {
      XCTAssertTrue(app.navigationBars["Transaction"].waitForExistence(timeout: 5))
    }
    XCTAssertTrue(app.staticTexts["Date, Thursday, February 15, 2024"].exists)
    XCTAssertTrue(app.staticTexts["Account, Sure Checking"].exists)
    XCTAssertTrue(app.staticTexts["Tags, Work"].exists)

    // The other visit to the same place opens its own detail.
    XCTAssertTrue(app.staticTexts["Also at Blue Bottle Coffee"].exists)
    app.buttons["Blue Bottle Coffee, Food & Drink · Feb 8, -$9.25"].tap()
    XCTAssertTrue(app.staticTexts["Date, Thursday, February 8, 2024"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["With Sam"].exists)
  }

  @MainActor
  func testSelectionSurvivesNarrowingAndWideningActivity() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "activity-resize"
    app.launch()
    try XCTSkipUnless(min(app.frame.width, app.frame.height) >= 600)
    let groceries = app.buttons["Whole Foods, Groceries, -$84.12"]
    XCTAssertTrue(groceries.waitForExistence(timeout: 10))
    groceries.tap()
    XCTAssertTrue(groceries.isSelected)
    let resize = app.buttons["Resize activity"]
    resize.tap()
    XCTAssertTrue(app.navigationBars["Transaction"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Whole Foods"].exists)
    resize.tap()
    XCTAssertTrue(groceries.waitForExistence(timeout: 5))
    XCTAssertTrue(groceries.isSelected)
  }

  @MainActor
  func testActivityTransfersAutomaticAndFilteredSelection() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "activity-resize"
    app.launch()
    try XCTSkipUnless(min(app.frame.width, app.frame.height) >= 600)
    let resize = app.buttons["Resize activity"]
    XCTAssertTrue(app.staticTexts["With Sam"].waitForExistence(timeout: 10))
    resize.tap()
    XCTAssertTrue(app.navigationBars["Transaction"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["With Sam"].exists)
    resize.tap()
    let groceries = app.buttons["Whole Foods, Groceries, -$84.12"]
    XCTAssertTrue(groceries.waitForExistence(timeout: 5))
    groceries.tap()
    app.buttons["Filter"].firstMatch.tap()
    app.buttons["Income"].tap()
    XCTAssertTrue(groceries.waitForNonExistence(timeout: 5))
    resize.tap()
    XCTAssertTrue(app.navigationBars["Transaction"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Payroll"].exists)
  }

  @MainActor
  func testPushedTransactionSurvivesLeavingTheDownloadedWindow() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "activity-move"
    app.launch()
    let row = app.buttons["Blue Bottle Coffee, Food & Drink, -$6.50"]
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.tap()
    XCTAssertTrue(app.staticTexts["With Sam"].waitForExistence(timeout: 5))
    app.buttons["Move beyond window"].tap()
    XCTAssertTrue(app.staticTexts["With Sam"].exists)
    // iOS 26 exposes Back in the navigation bar. Duo moves it to the side strip.
    let navigationBack = app.navigationBars["Transaction"].buttons.firstMatch
    let back = navigationBack.exists ? navigationBack : app.buttons["BackButton"]
    back.tap()
    XCTAssertTrue(app.staticTexts["Whole Foods"].waitForExistence(timeout: 5))
    XCTAssertFalse(row.exists)
  }

  @MainActor
  private func launchActivity() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "activity"
    app.launch()
    return app
  }
}
