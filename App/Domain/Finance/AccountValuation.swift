import Foundation

/// A value someone recorded for an account on a date. Sure sets the
/// account's balance to it from that day.
struct AccountValuation: Equatable, Identifiable, Sendable {
  var id: UUID
  var accountID: UUID
  var date: LocalDate
  var currency: CurrencyCode
  /// The amount as Sure wrote it. Sure documents this only as a string, so
  /// it may already be formatted for reading ("$1,250.00").
  var amountText: String
  /// The exact amount, when Sure sent a plain number. A formatted string is
  /// never guessed at: its separators mean different things by currency.
  var amount: Decimal?
  var notes: String?
}
