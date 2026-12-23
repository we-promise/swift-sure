import Foundation

/// Hold the editor's time zone fixed through save. The picker can display any
/// calendar, but Sure's year, month and day always describe a Gregorian date.
struct EditorDate {
  private let calendar: Calendar
  var selection: Date?

  var timeZone: TimeZone { calendar.timeZone }

  var day: LocalDate? {
    guard let selection else { return nil }
    return try? LocalDate(selection, in: calendar)
  }

  init(_ existing: LocalDate?, calendar: Calendar = .current, now: () -> Date = Date.init) {
    self.calendar = calendar
    guard let existing else {
      selection = now()
      return
    }
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.timeZone = calendar.timeZone
    selection = gregorian.date(from: DateComponents(year: existing.year, month: existing.month, day: existing.day))
    // Foundation can normalize a day skipped by a time-zone change into tomorrow.
    if day != existing { selection = nil }
  }
}
