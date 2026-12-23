import XCTest

extension XCUIApplication {
  /// iPad puts tabs above the content and can expose both the tab and its label as buttons.
  @MainActor
  func tappableTab(_ title: String) -> XCUIElement? {
    buttons.matching(identifier: title).allElementsBoundByIndex.first(where: \.isHittable)
  }
}
