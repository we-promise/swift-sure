import XCTest

final class AssistantKeyboardUITests: XCTestCase {
  @MainActor
  func testSwipingDownInMultiTurnConversationDismissesKeyboardAndKeepsTheDraft() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "assistant-history"
    app.launch()

    // Chat opens on a new conversation; choose the device before sending.
    let starter = app.buttons["Which subscriptions am I paying for?"]
    XCTAssertTrue(starter.waitForExistence(timeout: 10))
    app.buttons["Answer with"].tap()
    app.buttons["On this device"].tap()
    starter.tap()
    let transcript = app.scrollViews["assistant-transcript"]
    let answer = transcript.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "On-device fixture response"))
    XCTAssertTrue(answer.firstMatch.waitForExistence(timeout: 5))

    let composer = app.descendants(matching: .any)["assistant-composer"].firstMatch
    XCTAssertTrue(composer.waitForExistence(timeout: 5))
    composer.tap()
    composer.typeText("Compare that to last month")
    app.buttons["Send"].tap()
    let secondReply = answer.element(boundBy: 1)
    XCTAssertTrue(secondReply.waitForExistence(timeout: 5))

    composer.tap()
    composer.typeText("An unsent follow-up")
    let keyboard = app.keyboards.firstMatch
    XCTAssertTrue(keyboard.waitForExistence(timeout: 5))

    // The keyboard can cover the transcript's midpoint on shorter screens.
    XCTAssertTrue(secondReply.isHittable)
    secondReply.swipeDown()

    XCTAssertTrue(keyboard.waitForNonExistence(timeout: 5))
    XCTAssertEqual(composer.value as? String, "An unsent follow-up")

    // Back at the list, the chat that was just had is there to reopen.
    if app.buttons["Chats"].exists {
      app.buttons["Chats"].tap()
    } else {
      XCTAssertTrue(app.staticTexts["Chats"].exists)
    }
    let localChat = app.buttons.matching(NSPredicate(
      format: "identifier BEGINSWITH %@ AND label CONTAINS %@ AND label CONTAINS %@",
      "assistant-history-", "Which subscriptions am I paying for?", "On this device"
    )).firstMatch
    XCTAssertTrue(localChat.waitForExistence(timeout: 5))
    XCTAssertNotNil(app.tappableTab("Assistant"))
  }
}
