import XCTest

final class AssistantHistoryUITests: XCTestCase {
  @MainActor
  func testChatOpensOnANewChatAndSavedChatsReopenFromTheList() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "assistant-history"
    app.launch()

    // Chat opens on a new chat, with questions to start from.
    let question = app.buttons["Which subscriptions am I paying for?"]
    XCTAssertTrue(question.waitForExistence(timeout: 10))
    let newChat = app.buttons["New chat"]
    XCTAssertFalse(newChat.isEnabled)
    question.tap()

    let answer = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Sure fixture response")).firstMatch
    XCTAssertTrue(answer.waitForExistence(timeout: 10))

    // A new chat clears the screen; the old one is in the list.
    newChat.tap()
    XCTAssertTrue(answer.waitForNonExistence(timeout: 5))
    XCTAssertTrue(question.waitForExistence(timeout: 5))

    if app.buttons["Chats"].exists {
      app.buttons["Chats"].tap()
    } else {
      XCTAssertTrue(app.staticTexts["Chats"].exists)
    }
    let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "assistant-history-"))
    let server = rows.matching(NSPredicate(format: "label CONTAINS %@", "Budget planning")).firstMatch
    XCTAssertTrue(server.waitForExistence(timeout: 5))
    try app.performAccessibilityAudit(for: .sufficientElementDescription)

    // Picking a chat comes back with it open.
    server.tap()
    let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Saved Sure budget response")).firstMatch
    XCTAssertTrue(saved.waitForExistence(timeout: 5))
    XCTAssertTrue(newChat.isEnabled)

    if app.buttons["Chats"].exists { app.buttons["Chats"].tap() }
    let created = rows.matching(NSPredicate(format: "label CONTAINS %@", "Which subscriptions")).firstMatch
    XCTAssertTrue(created.waitForExistence(timeout: 5))
    created.tap()
    XCTAssertTrue(answer.waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["Which subscriptions am I paying for?"].exists)
  }
}
