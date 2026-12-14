import XCTest

@MainActor
final class HomeAndPlanUITests: XCTestCase {
  private func launch(_ scenario: String) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = scenario
    app.launch()
    return app
  }

  func testDownloadedNetWorthShowsItsAgeAndOpensDownloadDetails() {
    let app = launch("home-downloaded")
    XCTAssertTrue(app.staticTexts["Net worth, $48,210.37"].waitForExistence(timeout: 10))
    let capsule = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Net worth downloaded'")).firstMatch
    XCTAssertTrue(capsule.waitForExistence(timeout: 5))
    XCTAssertTrue(capsule.label.contains("ago"))
    XCTAssertFalse(app.staticTexts["LIVE"].exists)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "home-downloaded"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    capsule.tap()
    XCTAssertTrue(app.staticTexts["Downloaded net worth"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '2024'")).firstMatch.exists)
  }

  func testUnavailableNetWorthHasNoFreshnessBadge() {
    let app = launch("home-unavailable")
    XCTAssertTrue(app.staticTexts["Net worth, Unavailable"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["LIVE"].exists)
    XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Net worth downloaded'")).firstMatch.exists)
  }

  func testHomeShowsNetWorthTheMonthAndTheLatestTransactions() {
    let app = launch("home")

    XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Net worth, $48,210.37"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Assets, $61,455.12"].exists)
    XCTAssertTrue(app.staticTexts["Debts, $13,244.75"].exists)

    app.swipeUp()
    XCTAssertTrue(app.staticTexts["Income, +$3,203.12"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Left over, $1,062.47"].exists)

    app.swipeUp()
    XCTAssertTrue(app.staticTexts["Cash flow"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Housing, Spending, $1,400.00"].exists)
    XCTAssertTrue(app.buttons["Surplus, Left over, $1,062.47"].exists)

    app.swipeUp()
    XCTAssertTrue(app.staticTexts["Latest transactions"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Insights"].exists)
  }

  func testCashFlowOpensACategoryAndComesBack() {
    let app = launch("home")

    let housing = app.buttons["Housing, Spending, $1,400.00"]
    XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 10))
    for _ in 0..<4 where !housing.isHittable { app.swipeUp() }
    housing.tap()
    XCTAssertTrue(app.staticTexts["65.4% of spending"].waitForExistence(timeout: 5))

    app.buttons["Show the subcategories of Housing"].tap()
    let rent = app.buttons["Rent, Spending, $1,200.00"]
    XCTAssertTrue(rent.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Groceries, Spending, $312.40"].exists)
    rent.tap()
    XCTAssertTrue(app.staticTexts["85.7% of Housing"].waitForExistence(timeout: 5))

    app.buttons["All of the month"].tap()
    XCTAssertTrue(app.buttons["Groceries, Spending, $312.40"].waitForExistence(timeout: 5))
  }

  func testCashFlowExplorerZoomsIntoSubcategories() {
    let app = launch("home")

    let explore = app.buttons["Explore full screen"]
    XCTAssertTrue(app.staticTexts["Home"].waitForExistence(timeout: 10))
    for _ in 0..<4 where !explore.isHittable { app.swipeUp() }
    explore.tap()

    // On a phone the month fits at 1× without subcategories; zooming in
    // makes room for them.
    XCTAssertTrue(app.buttons["Groceries, Spending, $312.40"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Fit to screen"].isEnabled)
    app.scrollViews.firstMatch.pinch(withScale: 4, velocity: 2)
    XCTAssertTrue(app.buttons["Fit to screen"].isEnabled)
    let rent = app.buttons["Rent, Spending, $1,200.00"]
    XCTAssertTrue(rent.waitForExistence(timeout: 5))
    // Zooming keeps the pinch point in place; Rent may be off to one side.
    for _ in 0..<4 where rent.frame.midY < app.buttons["Done"].frame.maxY { app.swipeDown() }
    for _ in 0..<4 where rent.frame.midX > app.frame.maxX - 40 { app.swipeLeft() }
    rent.tap()
    XCTAssertTrue(app.staticTexts["85.7% of Housing"].waitForExistence(timeout: 5))

    app.buttons["Done"].tap()
    XCTAssertTrue(explore.waitForExistence(timeout: 5))
  }

  func testMoreOpensAccounts() {
    let app = launch("more")

    let accounts = app.buttons["Accounts, Balances and Apple Wallet"]
    XCTAssertTrue(accounts.waitForExistence(timeout: 10))
    accounts.tap()
    XCTAssertTrue(app.staticTexts["Accounts"].waitForExistence(timeout: 5))
  }

  func testPlanShowsWhatIsLeftAndFlagsACategoryOverItsBudget() {
    let app = launch("plan")

    XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Left to spend, $286.83, $713.17 spent of $1,000.00"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["By category"].exists)
    XCTAssertTrue(app.staticTexts["Transport, $164.80, $44.80 over the $120.00 budget"].exists)
    XCTAssertTrue(app.staticTexts["Groceries, $312.40, $287.60 left of $600.00"].exists)
  }

  func testPlanWithoutAServerOffersToSetOneUp() {
    let app = launch("plan-setup")

    XCTAssertTrue(app.staticTexts["Plan"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Know what’s left to spend."].waitForExistence(timeout: 10))
    XCTAssertTrue(app.otherElements["Illustration of a monthly budget with three categories"].exists)
    XCTAssertTrue(app.buttons["Set up my Sure server"].isHittable)
    XCTAssertTrue(app.staticTexts["7 days free, then $0.99 a month."].exists)
  }
}
