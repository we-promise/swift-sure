import SwiftUI

/// When a screen's data last came in. "Updated now" for the first ten
/// seconds, so a refresh never reads as "2 seconds ago", then how long ago.
struct UpdatedLabel: View {
  var date: Date

  var body: some View {
    TimelineView(.periodic(from: date, by: 5)) { timeline in
      Text(Self.text(for: date, now: timeline.date))
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }
  }

  static func text(for date: Date, now: Date) -> String {
    guard now.timeIntervalSince(date) >= 10 else { return String(localized: "Updated now") }
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    let ago = formatter.localizedString(for: date, relativeTo: now)
    return String(localized: "Updated \(ago)")
  }
}
