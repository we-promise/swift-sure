import Foundation

/// The two kinds of trade the app writes.
enum TradeSide: String, CaseIterable, Identifiable {
  case buy, sell

  var id: Self { self }

  var label: String {
    switch self {
    case .buy: String(localized: "Buy")
    case .sell: String(localized: "Sell")
    }
  }
}
