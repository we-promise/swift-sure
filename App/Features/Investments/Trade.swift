import Foundation

/// One trade on a Sure investment account.
struct Trade: Equatable, Identifiable {
  struct SecurityReference: Equatable {
    var id: UUID
    var ticker: String
    var name: String?
  }

  var id: UUID
  var date: LocalDate
  var name: String
  /// Sure's own wording of the trade's value. Formatted text, shown as it is.
  var amount: String
  var currency: CurrencyCode
  /// Shares, with the sign Sure gives them.
  var quantity: Decimal
  /// Sure's own wording of the price per share.
  var price: String
  var notes: String?
  /// Sure's label for the activity, such as "Buy" or "Dividend".
  var activityLabel: String?
  var accountID: UUID
  var accountName: String
  var security: SecurityReference?
  var categoryName: String?

  /// Whether this was a buy or a sell: Sure's label when it says so, else
  /// the sign of the quantity (Sure writes shares sold as negative).
  var side: TradeSide? {
    if let side = activityLabel.flatMap({ TradeSide(rawValue: $0.lowercased()) }) { return side }
    if quantity == 0 { return nil }
    return quantity < 0 ? .sell : .buy
  }

  /// The price as a number, when Sure sent it as a plain one.
  var priceValue: Decimal? { PlainDecimal.parse(price) }

  /// "Buy · 10 shares", or just the shares when the kind is not known.
  var line: String {
    let shares = String(localized: "\(abs(quantity).shareCount) shares")
    let kind = activityLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let word = kind.isEmpty ? side?.label : kind
    return word.map { "\($0) · \(shares)" } ?? shares
  }
}
