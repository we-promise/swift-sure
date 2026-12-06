import Foundation

/// A new buy or sell, as the person entered it.
struct TradeDraft: Equatable {
  /// Which security: one Sure already knows, or a ticker typed by hand.
  enum SecurityChoice: Equatable {
    case known(UUID)
    case ticker(String)
  }

  var accountID: UUID
  var date: LocalDate
  var side: TradeSide
  /// Always positive; `side` carries the direction.
  var quantity: Decimal
  var price: Decimal
  var security: SecurityChoice
}
