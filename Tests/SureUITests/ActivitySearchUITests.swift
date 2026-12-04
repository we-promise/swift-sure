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
  private func launchActivity() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "activity"
    app.launch()
    return app
  }
}
