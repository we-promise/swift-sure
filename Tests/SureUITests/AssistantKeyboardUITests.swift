import XCTest

final class AssistantKeyboardUITests: XCTestCase {
  @MainActor
  func testSwipingDownInMultiTurnConversationDismissesKeyboardAndKeepsTheDraft() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "assistant-history"
    app.launch()

    // The fixture is connected, so Sure's saved chat is listed and a new chat
    // can choose who answers.
    XCTAssertTrue(app.staticTexts["Budget planning"].waitForExistence(timeout: 10))
    app.buttons["New chat"].tap()
    let starter = app.buttons["Which subscriptions am I paying for?"]
    XCTAssertTrue(starter.waitForExistence(timeout: 5))
    app.buttons["Answer with"].tap()
    app.buttons["On this device"].tap()
    starter.tap()
    let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "On-device fixture response"))
    XCTAssertTrue(answer.firstMatch.waitForExistence(timeout: 5))

    let composer = app.descendants(matching: .any)["assistant-composer"].firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.tap()
    composer.typeText("Compare that to last month")
    app.buttons["Send"].tap()
    XCTAssertTrue(answer.element(boundBy: 1).waitForExistence(timeout: 5))

    composer.tap()
    composer.typeText("An unsent follow-up")
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))

    let transcript = app.scrollViews["assistant-transcript"]
    XCTAssertTrue(transcript.isHittable)
    transcript.swipeDown()

    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    XCTAssertEqual(composer.value as? String, "An unsent follow-up")

    // Back at the list, the chat that was just had is there to reopen.
    app.navigationBars.buttons.element(boundBy: 0).tap()
    XCTAssertTrue(app.staticTexts["On this device"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.tabBars.buttons["Assistant"].isHittable)
  }
}
