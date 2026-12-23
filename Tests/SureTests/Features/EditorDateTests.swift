import Foundation
import Testing
@testable import Sure

@Suite("Gregorian days in the financial editors")
struct EditorDateTests {
  @Test("Localized display preserves the stored day",
    arguments: [Calendar.Identifier.gregorian, .buddhist, .islamic, .japanese],
    ["America/Los_Angeles", "Asia/Tokyo", "Pacific/Kiritimati", "Europe/Paris"])
  func calendars(_ id: Calendar.Identifier, _ zone: String) throws {
    var calendar = Calendar(identifier: id)
    calendar.timeZone = try #require(TimeZone(identifier: zone))
    for iso in ["2026-12-23", "2024-02-29", "2026-03-08", "2026-03-29", "2026-11-01", "2026-12-31"] {
      let stored = try JSONDecoder().decode(LocalDate.self, from: Data("\"\(iso)\"".utf8))
      let editor = EditorDate(stored, calendar: calendar)
      #expect(editor.timeZone == calendar.timeZone)
      #expect(editor.day == stored)
      let instant = try #require(editor.selection)
      #expect(try LocalDate(instant, in: calendar).iso8601String == iso)
    }
  }

  @Test("Only a new record uses the clock, even if the time zone skipped a whole day")
  func missingDay() throws {
    var calendar = Calendar(identifier: .japanese)
    calendar.timeZone = try #require(TimeZone(identifier: "Pacific/Apia"))
    let skipped = try LocalDate(year: 2011, month: 12, day: 30)
    let existing = EditorDate(skipped, calendar: calendar, now: {
      Issue.record("Existing records must not fall back to today")
      return Date(timeIntervalSince1970: 0)
    })
    #expect(existing.selection == nil)
    #expect(existing.day == nil)
    let instant = try #require(ISO8601DateFormatter().date(from: "2026-12-31T15:30:00Z"))
    #expect(EditorDate(nil, calendar: calendar, now: { instant }).day?.iso8601String == "2027-01-01")
  }

  @Test("The encoded edit distinguishes an unrelated note from a date change")
  func outboundDates() throws {
    var calendar = Calendar(identifier: .buddhist)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    var original = BillFixture.payment(1, day: 10)
    original.date = try LocalDate(year: 2024, month: 2, day: 29)
    var editor = EditorDate(original.date, calendar: calendar)
    try checkWrites(try #require(editor.day), editing: original, expected: "2024-02-29", changed: false)
    // Still March 1 in Los Angeles. The instant has already crossed midnight UTC.
    editor.selection = ISO8601DateFormatter().date(from: "2024-03-02T02:00:00Z")
    try checkWrites(try #require(editor.day), editing: original, expected: "2024-03-01", changed: true)
  }

  private func checkWrites(
    _ day: LocalDate, editing row: FinanceTransaction, expected: String, changed: Bool
  ) throws {
    let edit = try #require(TransactionUpdate(editing: row, name: row.merchant, amount: row.editingAmount,
      classification: .expense, date: day, categoryID: nil, notes: "Review", merchantID: nil, tagIDs: []))
    let trade = TradeChange(date: day, notes: "Review", terms: nil)
    let encoder = JSONEncoder()
    let payment = try encoder.encode(TransactionWriteDTO.Fields(changes: edit))
    let investment = try encoder.encode(TradeWriteDTO.Fields(change: trade))
    let valuation = try encoder.encode(ValuationWriteDTO.Fields(amount: 23, date: day, notes: "Review"))
    let dates = try [payment, investment, valuation].map { body -> String? in
      struct Fields: Decodable { let date: String? }
      return try JSONDecoder().decode(Fields.self, from: body).date
    }
    #expect(dates == [changed ? expected : nil, expected, expected])
  }
}
