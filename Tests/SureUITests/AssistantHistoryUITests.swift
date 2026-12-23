import XCTest

final class AssistantHistoryUITests: XCTestCase {
  @MainActor
  func testConfirmedChatRenameAndDeletionSurviveReturningToHistory() throws {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchEnvironment["SURE_SCENARIO"] = "assistant-history"
    app.launch()
    let id = "00000000-0000-4000-8000-000000000701"
    let row = app.buttons["assistant-history-\(id)"]
    let menu = app.buttons["assistant-history-menu-\(id)"]
    func openList() {
      if app.buttons["Chats"].exists { app.buttons["Chats"].tap() }
      XCTAssertTrue(app.staticTexts["Chats"].exists || app.navigationBars["Chats"].exists)
    }
    func revisit() throws {
      try XCTUnwrap(app.tappableTab("Overview")).tap()
      XCTAssertTrue(app.staticTexts["Overview fixture"].waitForExistence(timeout: 5))
      try XCTUnwrap(app.tappableTab("Assistant")).tap()
      openList()
    }
    XCTAssertTrue(app.buttons["New chat"].waitForExistence(timeout: 8))
    openList()
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    XCTAssertTrue(row.label.contains("Budget planning"))
    menu.tap()
    app.buttons["Rename"].tap()
    let field = app.descendants(matching: .any)["assistant-rename-field"].firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.typeText(" reviewed")
    app.buttons["Save"].tap()
    let renamed = app.buttons.matching(NSPredicate(
      format: "identifier == %@ AND label CONTAINS[c] %@", "assistant-history-\(id)", "reviewed"
    )).firstMatch
    XCTAssertTrue(renamed.waitForExistence(timeout: 5))
    try revisit()
    XCTAssertTrue(renamed.waitForExistence(timeout: 5))
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Confirmed Sure chat rename after reopening"
    shot.lifetime = .keepAlways
    add(shot)
    menu.tap()
    app.buttons["Delete"].tap()
    app.buttons["Delete chat"].tap()
    XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    try revisit()
    let empty = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "No chats yet.")).firstMatch
    XCTAssertTrue(empty.waitForExistence(timeout: 5))
    XCTAssertFalse(row.exists)
  }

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
