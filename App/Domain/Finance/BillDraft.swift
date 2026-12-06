import Foundation

/// What a person typed for a bill Sure has not spotted by itself.
struct BillDraft: Equatable, Sendable {
  var name: String
  /// The usual amount, without a sign.
  var amount: Money
  var dayOfMonth: Int
  var accountID: UUID
  var autopay: Bool
  /// Sure wants both ends of the current cycle for a new repeating payment.
  var lastOccurrenceDate: LocalDate
  var nextExpectedDate: LocalDate
}
