import Foundation

/// What one account holds on the latest day Sure has holdings for it.
struct HoldingGroup: Equatable, Identifiable {
  var accountID: UUID
  var accountName: String
  var date: LocalDate
  var holdings: [Holding]

  var id: UUID { accountID }

  /// Sure records holdings day by day. Each account keeps only its latest
  /// day, so a position that was sold does not linger from an earlier one.
  /// Values are never added up: they arrive as formatted text, and accounts
  /// may be in different currencies.
  static func latest(from holdings: [Holding]) -> [HoldingGroup] {
    Dictionary(grouping: holdings, by: \.accountID)
      .compactMap { accountID, rows -> HoldingGroup? in
        guard let date = rows.map(\.date).max() else { return nil }
        let latest = rows
          .filter { $0.date == date }
          .sorted { ($0.ticker, $0.id.uuidString) < ($1.ticker, $1.id.uuidString) }
        guard let first = latest.first else { return nil }
        return HoldingGroup(accountID: accountID, accountName: first.accountName, date: date, holdings: latest)
      }
      .sorted {
        let order = $0.accountName.localizedCaseInsensitiveCompare($1.accountName)
        return order == .orderedSame ? $0.accountID.uuidString < $1.accountID.uuidString : order == .orderedAscending
      }
  }
}
