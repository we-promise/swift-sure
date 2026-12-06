import Foundation

/// What a person typed for an account's value on a date.
struct AccountValuationDraft: Equatable, Sendable {
  /// In the account's own currency, signed as Sure holds the balance.
  var amount: Decimal
  var date: LocalDate
  var notes: String
}
