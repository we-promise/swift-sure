import XCTest

final class SourceBoundaryUITests: XCTestCase {
  override func setUp() { continueAfterFailure = false }

  @MainActor
  func testWelcomeKeepsArtworkAboveHeadline() {
    let app = launch("first-run")
    let artwork = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label BEGINSWITH %@", "Illustration of a month")).firstMatch
    let headline = app.staticTexts["See where your money went this month."]
    XCTAssertTrue(artwork.waitForExistence(timeout: 10))
    XCTAssertTrue(headline.waitForExistence(timeout: 5))
    XCTAssertTrue(app.images["Sure"].exists)
    XCTAssertFalse(app.staticTexts["Sure"].exists)
    XCTAssertGreaterThan(artwork.frame.height, 0)
    XCTAssertLessThanOrEqual(artwork.frame.maxY, headline.frame.minY)
    app.buttons["Get started"].tap()
    XCTAssertTrue(app.buttons["Back"].waitForExistence(timeout: 5))
  }

  @MainActor
  func testActiveImportScrollsToContinue() {
    let app = launch("setup-import-short")
    XCTAssertTrue(app.staticTexts["Loading your accounts"].waitForExistence(timeout: 10))
    assertImportActionRequiresScrolling("Open Sure while loading", in: app)
  }

  @MainActor
  func testFailedImportKeepsProgressAndRetry() {
    let app = launch("setup-import-failed")
    XCTAssertTrue(app.staticTexts["Couldn’t load your accounts"].waitForExistence(timeout: 10))
    let progress = app.descendants(matching: .any)["Import progress"].firstMatch
    XCTAssertEqual(progress.value as? String, "Incomplete")
    XCTAssertTrue(app.buttons["Try again"].exists)
  }

  @MainActor
  func testPendingWalletImportKeepsOpenSureAvailable() {
    let app = launch("setup-import-wallet-pending")
    XCTAssertTrue(app.staticTexts["Wallet sync is pending"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.buttons["Open Sure"].wait(for: \.isHittable, toEqual: true, timeout: 5))
    XCTAssertFalse(app.staticTexts["You’re all set."].exists)
    XCTAssertFalse(app.buttons["Retry Wallet sync"].exists)
  }

  @MainActor
  func testReadyScrollsToWalletFailureAndOpenSure() {
    let app = launch("setup-import-done-wallet-failed-short")
    XCTAssertTrue(app.staticTexts["Some data couldn’t load"].waitForExistence(timeout: 15))
    assertImportActionRequiresScrolling("Open Sure", in: app)
    let note = app.descendants(matching: .any)
      .matching(NSPredicate(format: "label CONTAINS %@", "can’t send Wallet to a server")).firstMatch
    XCTAssertTrue(note.isHittable)
  }

  @MainActor
  private func assertImportActionRequiresScrolling(_ title: String, in app: XCUIApplication) {
    let scroll = app.scrollViews.firstMatch
    XCTAssertTrue(scroll.waitForExistence(timeout: 5))
    let button = app.buttons[title]
    XCTAssertFalse(button.isHittable)
    for _ in 0..<3 where !button.isHittable { scroll.swipeUp() }
    XCTAssertTrue(button.wait(for: \.isHittable, toEqual: true, timeout: 5))
  }

  @MainActor
  func testSwipeDismissesOnlyTheSelectedInsight() throws {
    for scenario in ["insight-dismissal", "insight-dismissal-dark"] {
      let app = launch(scenario)
      let row = app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000601"].firstMatch
      XCTAssertTrue(row.waitForExistence(timeout: 10))
      row.swipeLeft()
      XCTAssertTrue(row.waitForNonExistence(timeout: 5))
      XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
      XCTAssertTrue(app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000602"].firstMatch.exists)
      try app.performAccessibilityAudit(for: .sufficientElementDescription)
      app.terminate()
    }
  }

  @MainActor
  func testFailedSwipeKeepsTheInsightVisible() throws {
    let app = launch("insight-dismissal-failure")
    let row = app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000601"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.swipeLeft()
    XCTAssertTrue(app.staticTexts["insight-dismissal-error"].waitForExistence(timeout: 5))
    XCTAssertTrue(row.exists)
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
    XCTAssertTrue(app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000602"].firstMatch.exists)
  }

  @MainActor
  func testOneThirdSwipeHidesPendingInsightAndFailureRestoresIt() throws {
    let app = launch("insight-dismissal-pending-failure")
    let row = app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000601"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    let start = row.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
    start.press(forDuration: 0.1, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.60, dy: 0.5)))
    XCTAssertTrue(row.exists)
    XCTAssertFalse(app.buttons["Finish insight dismissal"].exists)
    start.press(forDuration: 0.1, thenDragTo: row.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.5)))
    let finish = app.buttons["Finish insight dismissal"]
    XCTAssertTrue(finish.waitForExistence(timeout: 5))
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000602"].firstMatch.exists)
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
    finish.tap()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["insight-dismissal-error"].exists)
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
  }

  @MainActor
  func testSuccessfulDismissalKeepsPendingInsightHidden() throws {
    let app = launch("insight-dismissal-pending")
    let row = app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000601"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.swipeLeft()
    let finish = app.buttons["Finish insight dismissal"]
    XCTAssertTrue(finish.waitForExistence(timeout: 5))
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    finish.tap()
    XCTAssertTrue(finish.waitForNonExistence(timeout: 5))
    XCTAssertFalse(row.exists)
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
  }

  @MainActor
  func testInsightSwipesKeepOverviewAndOtherSwipesChangeTabs() throws {
    let app = launch("insight-dismissal")
    let row = app.descendants(matching: .any)["insight-00000000-0000-4000-8000-000000000601"].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: 10))
    row.swipeRight()
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
    XCTAssertTrue(row.exists)
    app.staticTexts["tab-swipe-area"].swipeLeft()
    XCTAssertTrue(app.staticTexts["Assistant fixture"].waitForExistence(timeout: 5))
    app.staticTexts["Assistant fixture"].swipeRight()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
    row.swipeUp()
    XCTAssertTrue(app.tabBars.buttons["Overview"].isSelected)
    XCTAssertTrue(app.staticTexts["End of overview"].isHittable)
  }

  @MainActor
  func testConnectOpensLoginAndCogOpensSettings() throws {
    let app = launch("connection-routing")
    XCTAssertTrue(app.buttons["Connect to Sure"].waitForExistence(timeout: 10))
    app.buttons["Connect to Sure"].tap()
    XCTAssertTrue(app.textFields["Email"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.secureTextFields["Password"].exists)
    XCTAssertTrue(app.buttons["Continue with Apple"].exists)
    XCTAssertTrue(app.buttons["Continue with Google"].exists)
    XCTAssertFalse(app.navigationBars["Settings"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    try tapVisibleSettings(in: app)
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
    app.buttons["Server"].tap()
    XCTAssertTrue(app.textFields["settings-server-url"].waitForExistence(timeout: 10))
    // The presenting screen's bar stays in the tree under the sheet.
    app.navigationBars["Server"].buttons.firstMatch.tap()
    XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
    app.buttons["Done"].tap()
    XCTAssertTrue(app.buttons["Connect to Sure"].waitForExistence(timeout: 10))
    app.buttons["Settings"].tap()
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "settings-from-cog"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  @MainActor
  func testConnectPreservesSubscriptionGate() throws {
    let app = launch("connection-routing-locked")
    XCTAssertTrue(app.buttons["View subscription plans"].waitForExistence(timeout: 10))
    app.buttons["View subscription plans"].tap()
    XCTAssertTrue(app.buttons["Subscribe"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.textFields["Email"].exists)
    XCTAssertFalse(app.secureTextFields["Password"].exists)
    try tapVisibleSettings(in: app)
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.textFields["Email"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
  }

  @MainActor
  private func tapVisibleSettings(in app: XCUIApplication) throws {
    // A sheet can leave the presenting view's cog in the accessibility tree.
    let button = try XCTUnwrap(app.buttons.matching(identifier: "Settings")
      .allElementsBoundByIndex.first(where: \.isHittable), "Expected a tappable Settings button")
    button.tap()
  }

  @MainActor
  func testSettingsRemainAvailableWithoutSubscription() throws {
    let app = launch("settings-locked")
    XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Version 0000.00 (0)"].exists)
    XCTAssertFalse(app.buttons["Subscribe"].exists)
    XCTAssertTrue(app.buttons["Subscription"].exists)
    XCTAssertTrue(app.buttons["Appearance"].exists)
    XCTAssertTrue(app.buttons["Privacy"].exists)
    XCTAssertTrue(app.buttons["Developer"].exists)
    XCTAssertFalse(app.buttons["Continue with Passkey"].exists)
    XCTAssertFalse(app.buttons["Password or provider sign-in"].exists)
    app.buttons["Privacy"].tap()
    XCTAssertTrue(app.navigationBars["Privacy"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.switches["Usage analytics"].exists)
    XCTAssertTrue(app.switches["Crash reports"].exists)
    // iOS 26 exposes the previous title in the bar. Duo moves Back to the side strip.
    let navigationBack = app.navigationBars.buttons.firstMatch
    let back = navigationBack.exists ? navigationBack : app.buttons["BackButton"]
    back.tap()
    app.buttons["Appearance"].tap()
    XCTAssertTrue(app.switches["Hide amounts"].waitForExistence(timeout: 10))
    back.tap()
    app.buttons["Server"].tap()
    app.buttons["API key access"].firstMatch.tap()
    XCTAssertFalse(app.secureTextFields["settings-api-key"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    back.tap()
    let logout = app.buttons["Log Out"]
    for _ in 0..<3 where !logout.isHittable { app.swipeUp() }
    logout.tap()
    let explanation = try checkLogoutConfirmation(in: app, size: "default")
    app.buttons["Cancel"].tap()
    XCTAssertTrue(explanation.waitForNonExistence(timeout: 5))
    XCTAssertTrue(logout.isEnabled)
    logout.tap()
    XCTAssertTrue(explanation.waitForExistence(timeout: 5))
    try XCTUnwrap(app.buttons.matching(identifier: "Log Out").allElementsBoundByIndex.first { $0.isHittable }).tap()
    XCTAssertTrue(logout.waitForNonExistence(timeout: 10))
  }

  @MainActor
  func testLogoutExplainsPrivacyAtLargerSizes() throws {
    let app = openLogout(at: "UICTContentSizeCategoryAccessibilityM")
    _ = try checkLogoutConfirmation(in: app, size: "accessibility medium")
  }

  @MainActor
  func testLogoutExplanationAndCancelRemainReachableAtLargestTextSize() throws {
    let app = openLogout(at: "UICTContentSizeCategoryAccessibilityXXXL")
    let title = app.staticTexts["Log out of Sure?"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let scroll = app.scrollViews.containing(.staticText, identifier: "Log out of Sure?").firstMatch
    XCTAssertTrue(scroll.exists)
    XCTAssertTrue(scroll.frame.contains(title.frame))
    let explanation = logoutExplanation(in: app)
    XCTAssertTrue(explanation.exists)
    XCTAssertLessThanOrEqual(title.frame.maxY, explanation.frame.minY)
    let start = XCTAttachment(screenshot: app.screenshot())
    start.name = "Largest logout text before scrolling"
    start.lifetime = .keepAlways
    add(start)
    let cancel = app.buttons["Cancel"]
    for _ in 0..<4 where !cancel.isHittable || !scroll.frame.contains(cancel.frame) { scroll.swipeUp() }
    let confirm = try XCTUnwrap(app.buttons.matching(identifier: "Log Out").allElementsBoundByIndex.first { $0.isHittable })
    XCTAssertTrue(scroll.frame.contains(confirm.frame))
    XCTAssertTrue(scroll.frame.contains(cancel.frame))
    XCTAssertLessThanOrEqual(explanation.frame.maxY, confirm.frame.minY)
    XCTAssertLessThanOrEqual(confirm.frame.maxY, cancel.frame.minY)
    let end = XCTAttachment(screenshot: app.screenshot())
    end.name = "Largest logout text with both actions"
    end.lifetime = .keepAlways
    add(end)
    cancel.tap()
    XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Log Out"].isEnabled)
  }

  @MainActor
  private func openLogout(at size: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "settings-locked"
    app.launchArguments = ["-UIPreferredContentSizeCategoryName", size]
    app.launch()
    let logout = app.buttons["Log Out"]
    XCTAssertTrue(logout.waitForExistence(timeout: 10))
    for _ in 0..<4 where !logout.isHittable { app.swipeUp() }
    logout.tap()
    return app
  }

  @MainActor
  private func logoutExplanation(in app: XCUIApplication) -> XCUIElement {
    app.staticTexts.matching(NSPredicate(format: "label == %@",
      "This removes saved account data from this device and starts setup again. Your choices for usage analytics and crash reports stay the same.")).firstMatch
  }

  @MainActor
  private func checkLogoutConfirmation(in app: XCUIApplication, size: String) throws -> XCUIElement {
    let title = app.staticTexts["Log out of Sure?"]
    XCTAssertTrue(title.waitForExistence(timeout: 5))
    let message = logoutExplanation(in: app)
    XCTAssertTrue(message.waitForExistence(timeout: 5))
    let confirm = try XCTUnwrap(app.buttons.matching(identifier: "Log Out").allElementsBoundByIndex.first { $0.isHittable })
    let cancel = app.buttons["Cancel"]
    XCTAssertTrue(cancel.isHittable)
    for element in [title, message, confirm, cancel] {
      XCTAssertTrue(app.frame.contains(element.frame))
    }
    XCTAssertLessThanOrEqual(title.frame.maxY, message.frame.minY)
    XCTAssertLessThanOrEqual(message.frame.maxY, confirm.frame.minY)
    XCTAssertLessThanOrEqual(confirm.frame.maxY, cancel.frame.minY)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Logout keeps both privacy choices at \(size)"
    screenshot.lifetime = .keepAlways
    add(screenshot)
    return message
  }

  @MainActor
  func testSettingsAdvancedAPIKeyDraftInBothAppearances() throws {
    for scenario in ["settings-paid-light", "settings-paid-dark"] {
      let app = launch(scenario)
      XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 10))
      XCTAssertTrue(app.buttons["Subscription"].waitForExistence(timeout: 10))
      XCTAssertFalse(app.secureTextFields["settings-api-key"].exists)
      XCTAssertFalse(app.buttons["Continue with Passkey"].exists)
      app.buttons["Server"].tap()
      app.buttons["API key access"].firstMatch.tap()
      let key = app.secureTextFields["settings-api-key"]
      XCTAssertTrue(key.waitForExistence(timeout: 10))
      if !key.isHittable { app.swipeUp() }
      key.tap()
      key.typeText("unsaved-fixture-key")
      XCTAssertFalse(app.staticTexts["This key couldn’t be saved"].exists)
      XCTAssertFalse(app.staticTexts["Saved in Keychain"].exists)
      try app.performAccessibilityAudit(for: .sufficientElementDescription)
      let screenshot = XCTAttachment(screenshot: app.screenshot())
      screenshot.name = scenario
      screenshot.lifetime = .keepAlways
      add(screenshot)
      app.terminate()
    }
  }

  @MainActor
  func testGoogleSignInCanBeEnabledWithoutPasswordWhenServerWasNotConfigured() throws {
    try checkSignInWithoutConfiguredServer("Google")
  }

  @MainActor
  func testAppleSignInCanBeEnabledWithoutPasswordWhenServerWasNotConfigured() throws {
    try checkSignInWithoutConfiguredServer("Apple")
  }

  @MainActor
  func testPasskeySignInCanBeEnabledWithoutPasswordWhenServerWasNotConfigured() throws {
    try checkSignInWithoutConfiguredServer("Passkey")
  }

  @MainActor
  private func checkSignInWithoutConfiguredServer(_ method: String) throws {
    let app = launch("sign-in-no-server")
    let server = app.textFields["Server URL"]
    let button = app.buttons["Continue with \(method)"]
    XCTAssertTrue(server.waitForExistence(timeout: 10))
    for name in ["Google", "Apple", "Passkey"] {
      XCTAssertFalse(app.buttons["Continue with \(name)"].isEnabled)
    }
    XCTAssertTrue(app.staticTexts["Enter your Sure server’s HTTPS URL to enable sign-in."].exists)
    server.tap()
    server.typeText("https://sure.example.com")
    for name in ["Google", "Apple", "Passkey"] {
      let provider = app.buttons["Continue with \(name)"]
      XCTAssertTrue(provider.wait(for: \.isEnabled, toEqual: true, timeout: 5), "\(name) stayed disabled after server entry")
    }
    XCTAssertFalse(app.buttons["Continue"].isEnabled)
    // SSO needs a server, but never the password form's credentials.
    XCTAssertEqual(app.textFields["Email"].value as? String, "Email")
    // Start above the keyboard: a full-height swipe begins inside the keyboard.
    let scroll = app.scrollViews.firstMatch
    for _ in 0..<3 where app.keyboards.firstMatch.exists || !button.isHittable {
      let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
      let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
      start.press(forDuration: 0.1, thenDragTo: end)
    }
    XCTAssertTrue(button.isHittable)
    button.tap()
    XCTAssertTrue(app.descendants(matching: .any)["\(method) sign-in started in the test fixture."].firstMatch.waitForExistence(timeout: 10))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
  }

  @MainActor
  func testPasswordSecondFactorRetryInBothAppearances() throws {
    for scenario in ["sign-in-mfa-light", "sign-in-mfa-dark"] {
      let app = launch(scenario)
      let button = app.buttons["Continue"]
      XCTAssertTrue(button.waitForExistence(timeout: 10))
      button.tap()
      let code = app.textFields["Authentication code"]
      XCTAssertTrue(code.waitForExistence(timeout: 10))
      XCTAssertFalse(button.isEnabled)
      code.tap()
      code.typeText("000000")
      revealSignInAction(button, in: app)
      button.tap()
      XCTAssertTrue(app.staticTexts["That code wasn’t accepted. Enter a new code."].waitForExistence(timeout: 10))
      XCTAssertFalse(button.isEnabled)
      if !code.isHittable { app.scrollViews.firstMatch.swipeDown() }
      code.tap()
      code.typeText("123456")
      let screenshot = XCTAttachment(screenshot: app.screenshot())
      screenshot.name = scenario
      screenshot.lifetime = .keepAlways
      add(screenshot)
      try app.performAccessibilityAudit(for: .sufficientElementDescription)
      revealSignInAction(button, in: app)
      button.tap()
      XCTAssertTrue(code.waitForNonExistence(timeout: 10))
      app.terminate()
    }
  }

  @MainActor
  func testPasswordSecondFactorCanBeCancelled() {
    let app = launch("sign-in-mfa-light")
    let button = app.buttons["Continue"]
    XCTAssertTrue(button.waitForExistence(timeout: 10))
    button.tap()
    let code = app.textFields["Authentication code"]
    XCTAssertTrue(code.waitForExistence(timeout: 10))
    let cancel = app.buttons["Cancel verification"]
    revealSignInAction(cancel, in: app)
    cancel.tap()
    XCTAssertTrue(code.waitForNonExistence(timeout: 10))
    XCTAssertFalse(button.isEnabled)
    XCTAssertEqual(app.secureTextFields["Password"].value as? String, "Password")
  }

  @MainActor
  private func revealSignInAction(_ action: XCUIElement, in app: XCUIApplication) {
    guard !action.isHittable else { return }
    let keyboard = app.keyboards.firstMatch
    if keyboard.exists {
      // Pull down from the form into the keyboard to dismiss it interactively.
      let top = keyboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
      let start = top.withOffset(CGVector(dx: 0, dy: -44))
      let end = keyboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
      start.press(forDuration: 0.1, thenDragTo: end)
      XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    }

    let form = app.scrollViews.firstMatch
    for _ in 0..<2 where !action.isHittable { form.swipeUp() }
    XCTAssertTrue(action.wait(for: \.isHittable, toEqual: true, timeout: 5))
  }

  @MainActor
  func testDemoContinueShowsProgressInBothAppearances() throws {
    for scenario in ["sign-in-progress-light", "sign-in-progress-dark"] {
      let app = launch(scenario)
      let button = app.buttons["Continue"]
      XCTAssertTrue(button.waitForExistence(timeout: 10))
      XCTAssertTrue(button.isEnabled)
      let originalFrame = button.frame
      button.tap()
      let busy = NSPredicate(format: "value == %@ AND enabled == NO", "Signing in")
      expectation(for: busy, evaluatedWith: button)
      waitForExpectations(timeout: 10)
      XCTAssertEqual(button.frame, originalFrame)
      let screenshot = XCTAttachment(screenshot: app.screenshot())
      screenshot.name = scenario
      screenshot.lifetime = .keepAlways
      add(screenshot)
      try app.performAccessibilityAudit(for: .sufficientElementDescription)
      let cancel = app.buttons["Cancel"]
      for _ in 0..<3 where !cancel.isHittable { app.scrollViews.firstMatch.swipeUp() }
      cancel.tap()
      let idle = NSPredicate(format: "value != %@ AND enabled == YES", "Signing in")
      expectation(for: idle, evaluatedWith: button)
      waitForExpectations(timeout: 10)
      app.terminate()
    }
  }

  @MainActor
  func testSignInLightAppearance() throws {
    try checkSignInAppearance("setup-sign-in-light")
  }

  @MainActor
  func testSignInDarkAppearance() throws {
    try checkSignInAppearance("setup-sign-in-dark")
  }

  @MainActor
  func testSignInServerAttributionInBothAppearances() throws {
    for scenario in ["sign-in-light", "sign-in-dark"] {
      let app = launch(scenario)
      let attribution = app.descendants(matching: .any)["sign-in-server-attribution"].firstMatch
      XCTAssertTrue(attribution.waitForExistence(timeout: 10))
      for _ in 0..<3 where !attribution.isHittable {
        app.scrollViews.firstMatch.swipeUp()
      }
      XCTAssertEqual(attribution.label, "Sure server: demo.sure.am")
      XCTAssertTrue(attribution.isHittable)
      let screenshot = XCTAttachment(screenshot: app.screenshot())
      screenshot.name = "\(scenario)-server-attribution"
      screenshot.lifetime = .keepAlways
      add(screenshot)
      try app.performAccessibilityAudit(for: .sufficientElementDescription)
    }
  }

  @MainActor
  private func checkSignInAppearance(_ scenario: String) throws {
    let app = launch(scenario)
    let email = app.textFields["Email"]
    let password = app.secureTextFields["Password"]
    XCTAssertTrue(email.waitForExistence(timeout: 10))
    XCTAssertTrue(password.isHittable)
    XCTAssertFalse(app.buttons["Sign in"].isEnabled)
    XCTAssertTrue(app.staticTexts["Server address: demo.sure.am"].exists)
    XCTAssertFalse(app.buttons["Continue with Google"].exists)
    app.buttons["More options"].tap()
    XCTAssertTrue(app.buttons["Continue with Google"].waitForExistence(timeout: 4))
    XCTAssertTrue(app.buttons["Continue with Apple"].isEnabled)
    XCTAssertTrue(app.buttons["Use a passkey"].isEnabled)
    XCTAssertTrue(app.buttons["Create an account"].isEnabled)
    app.buttons["Cancel"].tap()
    try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
    let emptyFields = XCTAttachment(screenshot: app.screenshot())
    emptyFields.name = "\(scenario)-empty-fields"
    emptyFields.lifetime = .keepAlways
    add(emptyFields)
    email.tap()
    email.typeText("user@example.com")
    XCTAssertEqual(email.value as? String, "user@example.com")
    email.typeText("\n")
    XCTAssertTrue(password.wait(for: \.isHittable, toEqual: true, timeout: 5))
    // Type into the current focus to verify that Next moved it to Password.
    app.typeText("Password1!")
    XCTAssertEqual(email.value as? String, "user@example.com")
    app.buttons["Show password"].tap()
    XCTAssertTrue(app.textFields["Password"].waitForExistence(timeout: 4))
    app.buttons["Hide password"].tap()
    XCTAssertTrue(password.waitForExistence(timeout: 4))
    let continueButton = app.buttons["Sign in"]
    XCTAssertTrue(continueButton.isEnabled)
    if !continueButton.isHittable { revealSignInAction(continueButton, in: app) }
    // Entered single-line fields may scroll their text; audit sizing before editing.
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  #if DEBUG
  @MainActor
  func testDebugDeveloperPageShowsBuildKeys() throws {
    let app = launch("developer-debug")
    let postHog = app.descendants(matching: .any)["posthog-build-token"]
    XCTAssertTrue(postHog.waitForExistence(timeout: 10))
    XCTAssertTrue(postHog.label.contains("phc_ui_fixture"))
    let sentry = app.descendants(matching: .any)["sentry-build-dsn"]
    XCTAssertTrue(sentry.waitForExistence(timeout: 10))
    XCTAssertTrue(sentry.label.contains("https://publickey@o1.ingest.example/42"))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
  }

  @MainActor
  func testSubscriptionSheetKeepsPurchaseBarAtBottomWithoutTelemetryLinks() throws {
    let app = launch("subscription-sheet")
    let subscribe = app.buttons["Subscribe"]
    XCTAssertTrue(subscribe.waitForExistence(timeout: 10))
    XCTAssertTrue(subscribe.isHittable)
    XCTAssertFalse(app.switches["Usage analytics"].exists)
    XCTAssertFalse(app.switches["Crash reports"].exists)
    XCTAssertFalse(app.staticTexts["Renews automatically unless cancelled."].exists)
    XCTAssertFalse(app.staticTexts["$0.99 every 1 month. Cancel any time."].exists)
    // The price and the legal links sit under the button, inside the same bar.
    XCTAssertGreaterThan(subscribe.frame.maxY, app.frame.maxY - 140)
    XCTAssertTrue(app.staticTexts["$0.99 a month. Cancel anytime."].exists)
    XCTAssertTrue(app.buttons["Restore purchases"].isHittable)
    XCTAssertTrue(app.buttons["Terms"].exists || app.links["Terms"].exists)
    let purchasePosition = subscribe.frame.minY
    app.scrollViews.firstMatch.swipeUp()
    XCTAssertEqual(subscribe.frame.minY, purchasePosition, accuracy: 1)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  @MainActor
  func testSubscriptionOffersAChoiceOfPlansAndShowsWhatIsActive() throws {
    var app = launch("subscription-choice")
    XCTAssertTrue(app.buttons["Start 7 days free"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Then $9.99 a year. Cancel anytime."].exists)
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Monthly'")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Then $0.99 a month. Cancel anytime."].waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)

    app = launch("subscription-active")
    XCTAssertTrue(app.staticTexts["You’re subscribed."].waitForExistence(timeout: 10))
    XCTAssertTrue(app.links["Manage subscription"].exists || app.buttons["Manage subscription"].exists)
    XCTAssertFalse(app.buttons["Subscribe"].exists)
  }
  #endif

  @MainActor
  func testSynchronizedWalletUsesBackendCardAndSignedBalance() throws {
    let app = launch("wallet-synced")
    XCTAssertTrue(app.staticTexts["Synchronized Apple Card"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["Apple Card Preview"].exists)
    XCTAssertFalse(app.staticTexts["Institution unavailable"].exists)
    XCTAssertTrue(app.staticTexts["Apple Wallet"].firstMatch.exists)
    XCTAssertTrue(app.staticTexts["-$125.00"].exists)
    XCTAssertTrue(app.staticTexts["Apple Card (Monthly)"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.lifetime = .keepAlways
    add(screenshot)
    app.staticTexts["Synchronized Apple Card"].tap()
    XCTAssertTrue(app.navigationBars["Synchronized Apple Card"].waitForExistence(timeout: 10))
  }

  @MainActor
  func testOnboardingWalletPreview() throws {
    let app = launch("onboarding")
    XCTAssertTrue(app.staticTexts["Apple Card Preview"].waitForExistence(timeout: 10))
    app.buttons["Spending"].firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Wallet spending · On this device"].waitForExistence(timeout: 10))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  @MainActor
  func testConnectedAccountsIncludeWalletWhileReportingUsesSure() throws {
    let app = launch("connected")
    XCTAssertTrue(app.staticTexts["Sure Checking"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["Apple Card Preview"].waitForExistence(timeout: 10))
    XCTAssertTrue(app.staticTexts["On this iPhone"].exists)
    app.buttons["Spending"].firstMatch.tap()
    XCTAssertTrue(app.buttons["About spending comparison"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["Wallet spending · On this device"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  @MainActor
  func testSpendingFailureCanRetry() {
    let app = launch("failure")
    app.buttons["Spending"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 10))
    app.buttons["Try again"].tap()
    XCTAssertTrue(app.buttons["Try again"].waitForNonExistence(timeout: 10))
    XCTAssertFalse(app.staticTexts["Wallet spending · On this device"].exists)
  }

  @MainActor
  func testWalletRejectionShowsAccessibleProtocolCodeAndRepair() throws {
    let app = launch("wallet-rejection")
    let diagnostic = app.staticTexts["wallet-sync-batch-rejection"]
    XCTAssertTrue(diagnostic.waitForExistence(timeout: 10))
    XCTAssertTrue(diagnostic.label.contains("HTTP 422: invalid_payload"))
    XCTAssertTrue(diagnostic.label.contains("events[7].transaction.posted_at"))
    XCTAssertTrue(diagnostic.label.contains("A booked transaction has no posting date"))
    XCTAssertTrue(app.buttons["Repair Wallet sync"].exists)
    XCTAssertFalse(app.buttons["Sync Wallet accounts to your Sure family"].exists)
  }

  @MainActor
  func testWalletConsentPersistsAndWithdrawalCanBeCancelled() throws {
    let app = launch("wallet-consent", resetConsent: true)
    let label = "I understand this shares financial data with my Sure family"
    let toggle = app.switches[label]
    XCTAssertTrue(toggle.waitForExistence(timeout: 10))
    setWalletConsent(toggle, enabled: true)
    let enabled = NSPredicate(format: "value == '1'")
    expectation(for: enabled, evaluatedWith: toggle)
    waitForExpectations(timeout: 10)
    app.terminate()
    app.launchEnvironment["SURE_RESET_WALLET_CONSENT"] = "0"
    app.launch()
    XCTAssertTrue(toggle.waitForExistence(timeout: 10))
    XCTAssertEqual(toggle.value as? String, "1")
    setWalletConsent(toggle, enabled: false)
    XCTAssertTrue(app.buttons["Keep synchronized transactions"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Delete synchronized transactions"].exists)
    app.buttons["Cancel"].tap()
    XCTAssertEqual(toggle.value as? String, "1")
    setWalletConsent(toggle, enabled: false)
    app.buttons["Keep synchronized transactions"].tap()
    expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: toggle)
    waitForExpectations(timeout: 10)
    app.terminate()
    app.launch()
    XCTAssertTrue(toggle.waitForExistence(timeout: 10))
    XCTAssertEqual(toggle.value as? String, "0")
  }

  @MainActor
  func testWalletEnrollmentShowsAccessibleProgress() throws {
    let app = launch("wallet-sync")
    let consent = app.switches["I understand this shares financial data with my Sure family"]
    XCTAssertTrue(consent.waitForExistence(timeout: 10))
    consent.switches.firstMatch.tap()
    let enroll = app.buttons["Sync Wallet accounts to your Sure family"]
    XCTAssertTrue(enroll.isEnabled)
    enroll.tap()
    XCTAssertTrue(app.descendants(matching: .any)["wallet-sync-enrollment-progress"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["Sync Wallet accounts to your Sure family"].exists)
    try app.performAccessibilityAudit(for: .sufficientElementDescription)
    app.buttons["Finish fixture enrollment"].tap()
    XCTAssertTrue(app.buttons["Sync Wallet accounts to your Sure family"].waitForExistence(timeout: 10))
  }

  @MainActor
  private func setWalletConsent(_ toggle: XCUIElement, enabled: Bool) {
    let control = toggle.switches.firstMatch
    let start = control.coordinate(withNormalizedOffset: CGVector(dx: enabled ? 0.25 : 0.75, dy: 0.5))
    let end = control.coordinate(withNormalizedOffset: CGVector(dx: enabled ? 0.75 : 0.25, dy: 0.5))
    start.press(forDuration: 0.1, thenDragTo: end)
  }

  @MainActor
  private func launch(_ scenario: String, resetConsent: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = scenario
    app.launchEnvironment["SURE_RESET_WALLET_CONSENT"] = resetConsent ? "1" : "0"
    app.launch()
    return app
  }
}
