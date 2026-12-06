import Foundation

/// An edit to a trade. What is left nil is not sent, so Sure keeps it.
struct TradeChange: Equatable {
  /// Sure takes the kind, the quantity and the price of a trade together.
  struct Terms: Equatable {
    var side: TradeSide
    /// Always positive; `side` carries the direction.
    var quantity: Decimal
    var price: Decimal
  }

  var date: LocalDate
  var notes: String
  var terms: Terms?
}
