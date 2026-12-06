import Foundation

/// An account's balance at the end of one day, as Sure recorded it.
struct AccountBalancePoint: Equatable, Identifiable, Sendable {
  var id: UUID
  var date: LocalDate
  /// Sure's signed value: a debt is positive on an account that is owed.
  var balance: Money
}
