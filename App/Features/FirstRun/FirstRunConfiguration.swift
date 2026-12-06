import Foundation

/// Tunable inputs for first run.
struct FirstRunConfiguration: Equatable, Sendable {
  var region: FirstRunRegion
  var currentMonth: String
  var previousMonth: String

  static func resolve(
    preferences: any FirstRunPreferences,
    locale: Locale,
    calendar: Calendar,
    now: Date
  ) -> FirstRunConfiguration {
    let region = preferences.regionOverride().flatMap(FirstRunRegion.init(rawValue:)) ?? FirstRunRegion(locale: locale)
    let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).month(.wide).locale(locale)
    let previous = calendar.date(byAdding: .month, value: -1, to: now) ?? now
    return FirstRunConfiguration(
      region: region,
      currentMonth: now.formatted(style),
      previousMonth: previous.formatted(style)
    )
  }
}
