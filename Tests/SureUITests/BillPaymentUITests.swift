import XCTest

@MainActor
final class BillPaymentUITests: XCTestCase {
  func testInsuranceStaysDueUntilItsOwnPaymentArrives() throws {
    continueAfterFailure = false
    for paid in [false, true] {
      let app = XCUIApplication()
      app.launchEnvironment["SURE_SCENARIO"] = paid ? "bills-paid" : "bills-due"
      app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
      app.launch()
      let insurance = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Insurance'")).firstMatch
      XCTAssertTrue(insurance.waitForExistence(timeout: 10))
      XCTAssertEqual(app.staticTexts["Every bill is paid"].exists, paid)
      if !paid {
        XCTAssertTrue(app.staticTexts["$100.00"].firstMatch.exists)
        XCTAssertTrue(insurance.label.contains("Not seen yet"))
      }
      insurance.tap()
      let link = app.descendants(matching: .any).matching(
        NSPredicate(format: "label == %@", "Pay on the biller’s site")
      ).firstMatch
      if paid {
        XCTAssertTrue(app.staticTexts["Paid Aug 10"].waitForExistence(timeout: 6))
        XCTAssertFalse(link.exists)
      } else {
        XCTAssertTrue(link.waitForExistence(timeout: 6))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Insurance remains due after a supermarket purchase"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(app.staticTexts["Expected amount, $100.00"].exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped])
      }
      app.terminate()
    }
  }
}
