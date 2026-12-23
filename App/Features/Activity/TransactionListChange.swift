import Foundation

/// Only confirmed changes. The same membership rule applies to a visible
/// list, a response still in flight and a complete downloaded window.
enum TransactionListChange: Sendable {
  case transaction(TransactionChange)
  case tag(TagChange)

  @discardableResult
  func apply(to rows: inout [FinanceTransaction], accountID: UUID?, window: TransactionDateWindow?) -> Bool {
    switch self {
    case .transaction(.deleted(let id)):
      let count = rows.count
      rows.removeAll { $0.id == id }
      return rows.count != count
    case .transaction(.saved(let row)):
      let existing = rows.first { $0.id == row.id }
      let belongs: Bool
      if let window {
        belongs = (accountID == nil || row.accountID == accountID) && window.contains(row.date)
      } else {
        // Legacy downloads did not record coverage. Only keep a known member
        // whose account and date are unchanged.
        belongs = existing?.accountID == row.accountID && existing?.date == row.date
      }
      guard existing != nil || belongs else { return false }
      rows.removeAll { $0.id == row.id }
      if belongs {
        rows.append(row)
        rows = rows.sortedNewestFirst()
      }
      return true
    case .tag(let change):
      var changed = false
      for index in rows.indices {
        let updated = rows[index].applying(change)
        if updated != rows[index] {
          rows[index] = updated
          changed = true
        }
      }
      return changed
    }
  }
}
