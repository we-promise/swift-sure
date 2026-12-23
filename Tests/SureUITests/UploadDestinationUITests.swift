import XCTest

@MainActor
final class UploadDestinationUITests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  func testDemoCSVReviewAndSeparateImport() throws {
    let app = launch("upload-demo")
    let share = app.buttons["Send to demo for checking"]
    XCTAssertTrue(share.waitForExistence(timeout: 8))
    try verifyReview(app, demo: true)
    XCTAssertTrue(contains("Each check sends the entire file", in: app))
    XCTAssertFalse(app.buttons["Import"].exists)
    reach(share, in: app)
    share.tap()
    let confirm = app.buttons["Import"].firstMatch
    XCTAssertTrue(confirm.waitForExistence(timeout: 6))
    reach(confirm, in: app)
    XCTAssertTrue(app.staticTexts["This file is ready to import."].exists)
    confirm.tap()
    XCTAssertTrue(app.staticTexts["Import this file?"].waitForExistence(timeout: 5))
    XCTAssertTrue(contains("https://demo.sure.am", in: app))
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertFalse(app.staticTexts["Import started"].exists)
    confirm.tap()
    XCTAssertTrue(app.staticTexts["Import this file?"].waitForExistence(timeout: 5))
    app.buttons["Import"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Import started"].waitForExistence(timeout: 5))
  }

  func testPrivateCSVReviewAtLargeText() throws {
    let app = launch("upload-private", largeText: true)
    XCTAssertTrue(app.buttons["Send for checking"].waitForExistence(timeout: 8))
    try verifyReview(app, demo: false)
    let discard = app.buttons["Discard file"]
    reach(discard, in: app)
    discard.tap()
    XCTAssertTrue(app.buttons["Choose a file"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Import"].exists)
  }

  func testLargeDemoExportDoesNotSkipConsent() throws {
    let app = launch("upload-large")
    let allow = app.buttons["Allow sharing with the demo"]
    XCTAssertTrue(allow.waitForExistence(timeout: 8))
    try verifyReview(app, demo: true)
    XCTAssertTrue(contains("entire file in parts", in: app))
    XCTAssertFalse(app.buttons["Import"].exists)
    reach(allow, in: app)
    allow.tap()
    let confirm = app.buttons["Import"]
    XCTAssertTrue(confirm.waitForExistence(timeout: 5))
    confirm.tap()
    XCTAssertTrue(app.staticTexts["Import this file?"].waitForExistence(timeout: 5))
    app.buttons["Cancel"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Import"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.staticTexts["Import started"].exists)
  }

  func testDemoWalletNamesPublicAudienceBeforeEnrollment() throws {
    let app = launch("wallet-demo")
    let review = app.buttons["Review Wallet accounts"]
    XCTAssertTrue(review.waitForExistence(timeout: 8))
    review.tap()
    let share = app.buttons["Share with the public demo"]
    XCTAssertTrue(share.waitForExistence(timeout: 5))
    XCTAssertFalse(share.isEnabled)
    try verifyReview(app, demo: true)
    let first = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Wallet fixture")).firstMatch
    first.tap()
    XCTAssertTrue(share.isEnabled)
    let cancel = app.buttons["Cancel"]
    reach(cancel, in: app)
    cancel.tap()
    XCTAssertTrue(review.waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Stop Wallet sync"].exists)
  }

  private func launch(_ scenario: String, largeText: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"] }
    app.launchEnvironment["SURE_SCENARIO"] = scenario
    app.launch()
    return app
  }

  private func verifyReview(_ app: XCUIApplication, demo: Bool) throws {
    XCTAssertTrue(contains(demo ? "https://demo.sure.am" : "https://sure.example:8443/home", in: app))
    XCTAssertEqual(contains("Other people using the public demo", in: app), demo)
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Sharing review before transfer"
    shot.lifetime = .keepAlways
    add(shot)
  }

  private func contains(_ text: String, in app: XCUIApplication) -> Bool {
    app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.exists
  }

  private func reach(_ control: XCUIElement, in app: XCUIApplication) {
    for _ in 0..<5 where !control.isHittable { app.swipeUp() }
    XCTAssertTrue(control.isHittable)
  }
}
