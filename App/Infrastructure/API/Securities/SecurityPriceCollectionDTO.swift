import Foundation

/// `GET /api/v1/security_prices`.
struct SecurityPriceCollectionDTO: InvestmentPageDTO {
  var securityPrices: [SecurityPriceDTO]
  var pagination: PaginationDTO

  var items: [SecurityPriceDTO] { securityPrices }

  enum CodingKeys: String, CodingKey {
    case securityPrices = "security_prices"
    case pagination
  }
}

struct SecurityPriceDTO: Decodable {
  var id: UUID
  var date: LocalDate
  /// Formatted by the server.
  var price: String
  /// The exact decimal.
  var priceAmount: String
  var currency: String
  var provisional: Bool
  var security: SecurityDTO

  struct SecurityDTO: Decodable {
    var id: UUID
  }

  enum CodingKeys: String, CodingKey {
    case id, date, price, currency, provisional, security
    case priceAmount = "price_amount"
  }
}
