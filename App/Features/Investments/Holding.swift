import Foundation

/// One security held in one account on one day, as Sure reports it.
struct Holding: Equatable, Identifiable {
  var id: UUID
  var date: LocalDate
  /// Shares held. Exact.
  var quantity: Decimal
  /// Sure's own wording of the price per share. It is formatted text, not a
  /// number, so it is shown as it is and never calculated with.
  var price: String
  /// Sure's own wording of what the holding is worth.
  var amount: String
  var currency: CurrencyCode
  /// Sure's own wording of the average cost per share, when it knows one.
  var averageCost: String?
  var accountID: UUID
  var accountName: String
  var securityID: UUID
  var ticker: String
  var securityName: String?

  /// The security's name, or its ticker when Sure has no name for it.
  var displayName: String {
    let name = securityName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return name.isEmpty ? ticker : name
  }
}

extension Decimal {
  /// A share count as people read it: grouped, with up to eight decimals.
  var shareCount: String {
    formatted(.number.precision(.fractionLength(0...8)))
  }
}
