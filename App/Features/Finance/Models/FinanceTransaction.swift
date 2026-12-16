import Foundation

struct FinanceTransaction: Equatable, Identifiable {
  var id: UUID
  var merchant: String
  var category: String
  var symbol: String
  var date: LocalDate
  var amount: Money
  var kind: TransactionKind
  var accountID: UUID
  var detail = TransactionDetail()

  var signedAmount: Money {
    switch kind {
    case .income:
      amount
    case .expense:
      Money(minorUnits: -amount.minorUnits, currency: amount.currency)
    }
  }
}

extension Array where Element == FinanceTransaction {
  /// Sort positions first so each full transaction only moves once.
  func sortedNewestFirst() -> [Element] {
    indices.sorted { left, right in
      if self[left].date == self[right].date { return self[left].id < self[right].id }
      return self[left].date > self[right].date
    }.map { self[$0] }
  }
}
