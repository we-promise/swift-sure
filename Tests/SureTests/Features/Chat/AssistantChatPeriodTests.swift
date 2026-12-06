import Foundation
import Testing
@testable import Sure

@Suite("Grouping chats by when they were last used")
struct AssistantChatPeriodTests {
  @Test("Groups by calendar day, not by hours passed")
  func periods() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
    let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 1)))
    func period(hoursAgo: Double) -> AssistantChatPeriod {
      AssistantChatPeriod(of: now.addingTimeInterval(-hoursAgo * 3600), now: now, calendar: calendar)
    }
    #expect(period(hoursAgo: 0.5) == .today)
    // Two hours ago is already yesterday at one in the morning.
    #expect(period(hoursAgo: 2) == .yesterday)
    #expect(period(hoursAgo: 26) == .thisWeek)
    #expect(period(hoursAgo: 24 * 6) == .thisWeek)
    #expect(period(hoursAgo: 24 * 7) == .earlier)
    // A clock set back never puts a chat in the future.
    #expect(period(hoursAgo: -30) == .today)
  }
}
