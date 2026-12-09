import XCTest

@MainActor
final class MerchantLogoUITests: XCTestCase {
  func testRowsAndDetailRetainAccessibleNamesAndAmountsWithOptionalArtwork() {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "merchant-logos"
    app.launch()

    for name in ["Cafe logo", "Failed logo", "No logo", "Wallet purchase"] {
      let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
      XCTAssertTrue(row.waitForExistence(timeout: 10))
      XCTAssertTrue(row.label.contains("6.50"))
    }
    let rows = XCTAttachment(screenshot: app.screenshot())
    rows.name = "Merchant logos and category-symbol fallbacks"
    rows.lifetime = .keepAlways
    add(rows)

    app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Cafe logo")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Money out"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Cafe logo"].exists)
    let detail = XCTAttachment(screenshot: app.screenshot())
    detail.name = "Merchant logo detail"
    detail.lifetime = .keepAlways
    add(detail)

    app.navigationBars.buttons.firstMatch.tap()
    app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wallet purchase")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Money out"].waitForExistence(timeout: 5))
    let wallet = XCTAttachment(screenshot: app.screenshot())
    wallet.name = "Wallet category-symbol fallback"
    wallet.lifetime = .keepAlways
    add(wallet)
  }
}
