import Testing
@testable import Sure

@Suite("App section navigation")
struct AppSectionTests {
  @Test("Moves between adjacent sections in display order")
  func adjacentSections() {
    #expect(AppSection.home.moving(by: 1) == .activity)
    #expect(AppSection.activity.moving(by: 1) == .plan)
    #expect(AppSection.plan.moving(by: 1) == .chat)
    #expect(AppSection.chat.moving(by: 1) == .more)
    #expect(AppSection.more.moving(by: -1) == .chat)
  }

  @Test("Stops at the first and last sections")
  func boundaries() {
    #expect(AppSection.home.moving(by: -1) == .home)
    #expect(AppSection.more.moving(by: 1) == .more)
  }
}
