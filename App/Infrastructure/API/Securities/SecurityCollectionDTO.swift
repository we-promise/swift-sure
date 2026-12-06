import Foundation

/// `GET /api/v1/securities`.
struct SecurityCollectionDTO: InvestmentPageDTO {
  var securities: [SecurityDTO]
  var pagination: PaginationDTO

  var items: [SecurityDTO] { securities }
}

struct SecurityDTO: Decodable {
  var id: UUID
  var ticker: String
  var name: String?
  var kind: String
  var countryCode: String?
  var exchangeMIC: String?
  var exchangeAcronym: String?
  var exchangeOperatingMIC: String?
  var exchangeName: String?
  var offline: Bool
  var offlineReason: String?
  var websiteURL: String?
  var firstProviderPriceOn: LocalDate?

  enum CodingKeys: String, CodingKey {
    case id, ticker, name, kind, offline
    case countryCode = "country_code"
    case exchangeMIC = "exchange_mic"
    case exchangeAcronym = "exchange_acronym"
    case exchangeOperatingMIC = "exchange_operating_mic"
    case exchangeName = "exchange_name"
    case offlineReason = "offline_reason"
    case websiteURL = "website_url"
    case firstProviderPriceOn = "first_provider_price_on"
  }
}
