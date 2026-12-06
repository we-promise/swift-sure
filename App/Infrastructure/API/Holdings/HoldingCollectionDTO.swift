import Foundation

/// `GET /api/v1/holdings`.
struct HoldingCollectionDTO: InvestmentPageDTO {
  var holdings: [HoldingDTO]
  var pagination: PaginationDTO

  var items: [HoldingDTO] { holdings }
}

struct HoldingDTO: Decodable {
  var id: UUID
  var date: LocalDate
  var qty: String
  /// Formatted by the server, for example "$190.12".
  var price: String
  var amount: String
  var currency: String
  var avgCost: String?
  var account: TransactionCollectionDTO.AccountDTO
  var security: SecurityDTO

  struct SecurityDTO: Decodable {
    var id: UUID
    var ticker: String
    var name: String?
  }

  enum CodingKeys: String, CodingKey {
    case id, date, qty, price, amount, currency, account, security
    case avgCost = "avg_cost"
  }
}
