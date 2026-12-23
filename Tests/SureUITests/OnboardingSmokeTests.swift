import XCTest

@MainActor
final class OnboardingSmokeTests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  func testPlanSelectionAtLargeTextSizes() {
    let app = XCUIApplication()
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
    app.launchEnvironment["SURE_SCENARIO"] = "setup-step-subscribe"
    app.launch()
    let yearly = app.buttons["Yearly, $9.99"]
    let monthly = app.buttons["Monthly, $0.99"]
    XCTAssertTrue(monthly.waitForExistence(timeout: 6))
    XCTAssertTrue(yearly.isSelected)
    for _ in 0..<3 where !monthly.isHittable { app.scrollViews.firstMatch.swipeUp() }
    XCTAssertFalse(monthly.frame.intersects(yearly.frame))
    monthly.tap()
    XCTAssertTrue(app.staticTexts["Then $0.99 a month. Cancel anytime."].waitForExistence(timeout: 4))
    XCTAssertTrue(monthly.isSelected)
    XCTAssertFalse(yearly.isSelected)
  }

  func testServerWalkthrough() throws {
    let app = start()
    tap("My Sure server", in: app)
    tap("Start 7 days free", in: app)
    XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 6))
    XCTAssertEqual(app.textFields.firstMatch.value as? String, "sure.example.com")
    tap("Connect", in: app)
    XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 6))
    XCTAssertFalse(app.buttons["Sign in with Authentik"].exists)
    XCTAssertTrue(app.staticTexts["Server address: sure.example.com"].exists)
    XCTAssertEqual(app.textFields["Email"].value as? String, "alex@example.com")
    tap("Sign in", in: app)
    XCTAssertTrue(app.staticTexts["Verification code"].waitForExistence(timeout: 5))
    tap("Verify code", in: app)
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "already lets Sure read Wallet"))
      .firstMatch.waitForExistence(timeout: 5))
    tap("Review Wallet accounts", in: app)
    let share = app.buttons["Share selected accounts"]
    XCTAssertTrue(share.waitForExistence(timeout: 6))
    XCTAssertFalse(share.isEnabled)
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "https://sure.example.com")).firstMatch.exists)
    let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Apple Card")).firstMatch
    XCTAssertTrue(card.waitForExistence(timeout: 6))
    card.tap()
    XCTAssertTrue(card.isSelected)
    XCTAssertTrue(share.isEnabled)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Setup Wallet sharing review"
    shot.lifetime = .keepAlways
    add(shot)
    tap("Share selected accounts", in: app)
    XCTAssertTrue(app.staticTexts["Stay informed"].waitForExistence(timeout: 5))
    tap("Turn on alerts", in: app)
    let progress = app.descendants(matching: .any)["Import progress"].firstMatch
    XCTAssertTrue(app.staticTexts["You’re all set."].waitForExistence(timeout: 15),
      "Import stopped at \(progress.value as? String ?? "unknown progress")")
    XCTAssertEqual(progress.value as? String, 1.0.formatted(.percent.precision(.fractionLength(0))))
    tap("Open Sure", in: app)
    XCTAssertTrue(app.staticTexts["Sample data"].waitForExistence(timeout: 6))
    tap("Replay welcome", in: app)
    XCTAssertTrue(app.buttons["Get started"].waitForExistence(timeout: 6))
  }

  func testConnectKeepsServerPort() {
    signInWithPort(usingKeyboard: false)
  }

  func testKeyboardContinueKeepsServerPort() {
    signInWithPort(usingKeyboard: true)
  }

  private func signInWithPort(usingKeyboard: Bool) {
    let app = start()
    tap("My Sure server", in: app)
    tap("Start 7 days free", in: app)
    let address = app.textFields.firstMatch
    XCTAssertTrue(address.waitForExistence(timeout: 6))
    address.tap()
    address.typeText(":8443")
    if usingKeyboard {
      address.typeText("\n")
    } else {
      tap("Connect", in: app)
    }
    XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 6))
    XCTAssertTrue(app.staticTexts["Server address: sure.example.com:8443"].exists)
    let email = app.textFields["Email"]
    email.tap()
    email.typeText("alex@example.com")
    let password = app.secureTextFields["Password"]
    password.tap()
    password.typeText("sample")
    XCTAssertTrue(app.buttons["Sign in"].isEnabled)
    tap("More options", in: app)
    XCTAssertTrue(app.buttons["Use a passkey"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Use a passkey"].isEnabled)
    XCTAssertTrue(app.buttons["Use an API key"].isEnabled)
  }

  func testChangingServerClearsPasswordAndAPIKey() {
    let app = start()
    tap("My Sure server", in: app)
    tap("Start 7 days free", in: app)
    tap("Connect", in: app)
    XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 6))
    XCTAssertTrue(app.buttons["Sign in"].isEnabled)
    tap("Back", in: app)
    let address = app.textFields.firstMatch
    XCTAssertTrue(address.waitForExistence(timeout: 6))
    address.tap()
    address.typeText("2\n")
    XCTAssertTrue(app.buttons["More options"].waitForExistence(timeout: 6))
    XCTAssertFalse(app.buttons["Sign in"].isEnabled)
    XCTAssertEqual(app.secureTextFields["Password"].value as? String, "Password")
    tap("More options", in: app)
    tap("Use an API key", in: app)
    XCTAssertTrue(app.secureTextFields["API key"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["Connect"].isEnabled)
  }

  func testRetryWalletSyncKeepsOtherResults() {
    let app = start()
    tap("Preview options", in: app)
    tap("Preview a Wallet sync failure", in: app)
    XCTAssertTrue(app.staticTexts["Some data couldn’t load"].waitForExistence(timeout: 15))
    let progress = app.descendants(matching: .any)["Import progress"].firstMatch
    XCTAssertEqual(progress.value as? String, "Incomplete")
    tap("Retry Wallet sync", in: app)
    XCTAssertTrue(app.staticTexts["You’re all set."].waitForExistence(timeout: 6))
    XCTAssertEqual(progress.value as? String, 1.0.formatted(.percent.precision(.fractionLength(0))))
    XCTAssertFalse(app.buttons["Retry Wallet sync"].exists)
    tap("Open Sure", in: app)
    XCTAssertTrue(app.staticTexts["Sample data"].waitForExistence(timeout: 6))
  }

  func testDemoSkipsSignInAndPermissions() {
    let app = start()
    tap("Try the demo", in: app)
    XCTAssertTrue(app.staticTexts["Demo data"].waitForExistence(timeout: 15))
    tap("Connect my server", in: app)
    XCTAssertTrue(app.buttons["Start 7 days free"].waitForExistence(timeout: 6))
  }

  func testAccountCreationFromSignInOptions() {
    let app = start()
    tap("My Sure server", in: app)
    tap("Start 7 days free", in: app)
    tap("Connect", in: app)
    tap("More options", in: app)
    tap("Create an account", in: app)
    XCTAssertTrue(app.textFields["First name"].waitForExistence(timeout: 5))
    tap("Back", in: app)
    tap("More options", in: app)
    tap("Sign in with Authentik", in: app)
    XCTAssertTrue(app.buttons["Review Wallet accounts"].waitForExistence(timeout: 6))
  }

  func testAlternateSignInAndSkippingPermissions() {
    let app = start()
    tap("My Sure server", in: app)
    tap("Start 7 days free", in: app)
    tap("Connect", in: app)
    tap("More options", in: app)
    XCTAssertTrue(app.buttons["Sign in with Authentik"].waitForExistence(timeout: 6))
    tap("Use an API key", in: app)
    XCTAssertTrue(app.secureTextFields["API key"].waitForExistence(timeout: 5))
    tap("Connect", in: app)
    XCTAssertTrue(app.buttons["Review Wallet accounts"].waitForExistence(timeout: 6))
    tap("Not now", in: app)
    XCTAssertTrue(app.buttons["Turn on alerts"].waitForExistence(timeout: 6))
    tap("Not now", in: app)
    XCTAssertTrue(app.staticTexts["You’re all set."].waitForExistence(timeout: 15))
    XCTAssertFalse(app.staticTexts["Wallet accounts"].exists)
    tap("Open Sure", in: app)
    XCTAssertTrue(app.staticTexts["Sample data"].waitForExistence(timeout: 6))
  }

  private func start() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "smoke"
    app.launch()
    tap("Get started", in: app)
    return app
  }

  private func tap(_ label: String, in app: XCUIApplication) {
    let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 10), label)
    for _ in 0..<3 where !button.isHittable { app.scrollViews.firstMatch.swipeUp() }
    XCTAssertTrue(button.isEnabled, label)
    button.tap()
  }
}
