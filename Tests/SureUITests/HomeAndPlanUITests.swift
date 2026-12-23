import XCTest

@MainActor
final class HomeAndPlanUITests: XCTestCase {
  private func launch(_ scenario: String, holdReads: Bool = false) -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = scenario
    if holdReads { app.launchArguments = ["-SURE_HOLD_READS", "YES"] }
    app.launch()
    return app
  }

  func testLoadingKeepsTheColumnsOfEachPage() {
    for (scenario, left, right) in [
      ("home", "Loading your finances…", "Loading transactions…"),
      ("activity", "Loading transactions…", "Loading transaction…"),
      ("plan", "Loading budget…", "Loading categories…")
    ] {
      let app = launch(scenario, holdReads: true)
      let first = app.descendants(matching: .any)[left].firstMatch
      let second = app.descendants(matching: .any)[right].firstMatch
      XCTAssertTrue(first.waitForExistence(timeout: 10))
      if min(app.frame.width, app.frame.height) >= 600 {
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.maxX, second.frame.minX)
      } else if scenario == "activity" {
        XCTAssertFalse(second.exists)
      }
      app.terminate()
    }
  }

  func testHomeFitsWholeRowsAndKeepsEveryTransactionReachable() throws {
    var counts: [Int] = []
    for scenario in ["home-full", "home-wrapped"] {
      let app = launch(scenario)
      let prefix = scenario == "home-full" ? "Market " : "Household Appliance"
      let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
      XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
      let count = rows.count
      if min(app.frame.width, app.frame.height) < 600 {
        XCTAssertEqual(count, 5)
      } else {
        XCTAssertTrue((6...10).contains(count))
        let last = rows.element(boundBy: count - 1)
        XCTAssertGreaterThanOrEqual(last.frame.height, 68)
        XCTAssertLessThanOrEqual(last.frame.maxY, app.staticTexts["Insights"].frame.minY)
        counts.append(count)
      }
      app.buttons["See all"].tap()
      XCTAssertTrue(app.staticTexts["Transactions"].waitForExistence(timeout: 5))
      XCTAssertTrue(rows.element(boundBy: 11).waitForExistence(timeout: 5))
      app.terminate()
    }
    if counts.count == 2 { XCTAssertLessThan(counts[1], counts[0]) }
  }

  func testDashboardAdaptsToInsightAndTransactionCounts() throws {
    for scenario in ["home-five", "home-one", "home-short", "home-empty"] {
      let app = launch(scenario)
      try XCTSkipUnless(min(app.frame.width, app.frame.height) >= 600)
      let insights = app.staticTexts["Insights"]
      XCTAssertTrue(insights.waitForExistence(timeout: 10))
      for _ in 0..<3 where !insights.isHittable { app.swipeUp() }
      let month = app.buttons["Previous month"]
      XCTAssertTrue(month.exists)
      if scenario == "home-empty" || scenario == "home-short" {
        XCTAssertLessThan(month.frame.maxY, insights.frame.minY)
        XCTAssertLessThan(app.staticTexts["Spending"].frame.maxX, insights.frame.minX)
      } else {
        XCTAssertLessThan(month.frame.maxX, insights.frame.minX)
        XCTAssertEqual(month.frame.midY, insights.frame.midY, accuracy: 5)
      }
      let next = app.buttons["Next insight"]
      if scenario == "home-five" {
        let height = app.staticTexts["Cash flow"].frame.minY - insights.frame.minY
        for _ in 1..<5 { next.tap() }
        XCTAssertTrue(app.staticTexts["Savings reminder 5"].exists)
        XCTAssertFalse(next.isEnabled)
        XCTAssertEqual(app.staticTexts["Cash flow"].frame.minY - insights.frame.minY, height, accuracy: 5)
        app.buttons["Previous insight"].tap()
        XCTAssertTrue(app.staticTexts["Savings reminder 4"].exists)
      } else if scenario != "home-short" {
        XCTAssertFalse(next.exists)
        XCTAssertTrue(app.staticTexts[scenario == "home-one" ? "Put idle cash to work" : "Nothing to flag right now."].exists)
      }
      app.terminate()
    }
  }

  func testLargePurchaseWithAccessibilityTextAndPrivacy() {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "home-large"
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
    app.launch()
    let purchase = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "International Household")).firstMatch
    XCTAssertTrue(purchase.waitForExistence(timeout: 10))
    XCTAssertTrue(purchase.label.contains("123,456,789.01"))
    let viewport = app.scrollViews.firstMatch.frame
    XCTAssertGreaterThanOrEqual(purchase.frame.minX, viewport.minX)
    XCTAssertLessThanOrEqual(purchase.frame.maxX, viewport.maxX)
    XCTAssertFalse(app.buttons["Next insight"].exists)
    let hide = app.buttons["Hide amounts"]
    let show = app.buttons["Show amounts"]
    if show.exists { show.tap() }
    hide.tap()
    XCTAssertTrue(show.waitForExistence(timeout: 5))
    XCTAssertTrue(purchase.label.contains("123,456,789.01"))
    show.tap()
    XCTAssertTrue(hide.waitForExistence(timeout: 5))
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

    // A wide Home chart can already contain the same nodes as the cover.
    let explorer = app.scrollViews["cash-flow-explorer"]
    XCTAssertTrue(explorer.waitForExistence(timeout: 5))
    XCTAssertTrue(explorer.buttons["Groceries, Spending, $312.40"].exists)
    XCTAssertFalse(app.buttons["Fit to screen"].isEnabled)
    let rent = explorer.buttons["Rent, Spending, $1,200.00"]
    let fitsAtStart = rent.isHittable
    explorer.pinch(withScale: 4, velocity: 2)
    XCTAssertTrue(app.buttons["Fit to screen"].isEnabled)
    XCTAssertTrue(rent.waitForExistence(timeout: 5))
    if fitsAtStart {
      // On the Duo, reset the zoom to bring the entire graph back into view.
      app.buttons["Fit to screen"].tap()
      XCTAssertFalse(app.buttons["Fit to screen"].isEnabled)
    } else {
      for _ in 0..<4 where rent.frame.midY < app.buttons["Done"].frame.maxY { explorer.swipeDown() }
      for _ in 0..<4 where rent.frame.midX > app.frame.maxX - 40 { explorer.swipeLeft() }
    }
    rent.tap()
    XCTAssertTrue(app.staticTexts["85.7% of Housing"].waitForExistence(timeout: 5))

    app.buttons["Done"].tap()
    XCTAssertTrue(explore.waitForExistence(timeout: 5))
  }

  func testMorePreservesNestedAccountHistoryOnResize() throws {
    let app = launch("more-resize")
    try XCTSkipUnless(min(app.frame.width, app.frame.height) >= 600)
    let account = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sure Checking")).firstMatch
    XCTAssertTrue(account.waitForExistence(timeout: 10))
    account.tap()
    let history = app.navigationBars["Sure Checking"]
    XCTAssertTrue(history.waitForExistence(timeout: 5))
    for _ in 0..<2 {
      app.buttons["Resize more"].tap()
      XCTAssertTrue(history.exists)
    }
  }

  func testMoreShowsEmptyAccounts() {
    let app = launch("more-empty")
    let accounts = app.buttons["Accounts, Balances and Apple Wallet"]
    XCTAssertTrue(accounts.waitForExistence(timeout: 10))
    accounts.tap()
    XCTAssertTrue(app.staticTexts["No accounts yet."].waitForExistence(timeout: 5))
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

  func testPlanCountsASharedLimitOnce() throws {
    let app = launch("plan-inherited")
    let headline = app.staticTexts["Left to spend, $400.00, $100.00 spent of $500.00"]
    XCTAssertTrue(headline.waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Food, $100.00, $400.00 left of $500.00"].exists)
    XCTAssertTrue(app.staticTexts["Groceries, $100.00, Shares the parent budget of $500.00"].exists)
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Food and Groceries share one budget"
    shot.lifetime = .keepAlways
    add(shot)
  }

  func testPlanUsesTheSignedBalanceAndOmitsUnavailableTotals() {
    for (scenario, label) in [
      ("plan-zero", "Left to spend, $0.00, $1,000.00 spent of $1,000.00"),
      ("plan-over", "Over budget by, $25.00, $1,025.00 spent of $1,000.00")
    ] {
      let app = launch(scenario)
      XCTAssertTrue(app.staticTexts[label].waitForExistence(timeout: 10))
      app.terminate()
    }
    let app = launch("plan-legacy")
    XCTAssertTrue(app.staticTexts["By category"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts.matching(
      NSPredicate(format: "label CONTAINS 'Left to spend' OR label CONTAINS 'Over budget by'")
    ).firstMatch.exists)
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
