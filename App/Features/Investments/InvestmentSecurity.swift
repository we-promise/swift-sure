import Foundation

/// A stock, fund or other security that Sure's investment data refers to.
struct InvestmentSecurity: Equatable, Identifiable {
  enum Kind: String {
    case standard, cash
  }

  var id: UUID
  var ticker: String
  var name: String?
  var kind: Kind
  var countryCode: String?
  var exchangeName: String?
  var exchangeAcronym: String?
  var exchangeMIC: String?
  var exchangeOperatingMIC: String?
  /// Sure no longer fetches prices for it.
  var isOffline: Bool
  var offlineReason: String?
  var websiteURL: URL?
  var firstPriceOn: LocalDate?

  var displayName: String {
    let name = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return name.isEmpty ? ticker : "\(ticker) · \(name)"
  }

  /// The exchange by its best-known name.
  var exchange: String? {
    [exchangeName, exchangeAcronym, exchangeOperatingMIC, exchangeMIC]
      .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .first { !$0.isEmpty }
  }
}
