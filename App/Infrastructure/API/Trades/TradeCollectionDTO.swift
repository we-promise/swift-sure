import Foundation

/// `GET /api/v1/trades`.
struct TradeCollectionDTO: InvestmentPageDTO {
  var trades: [TradeDTO]
  var pagination: PaginationDTO

  var items: [TradeDTO] { trades }
}

struct TradeDTO: Decodable {
  var id: UUID
  var date: LocalDate
  var amount: String
  var currency: String
  var name: String
  var notes: String?
  var qty: String
  var price: String
  var investmentActivityLabel: String?
  var account: TransactionCollectionDTO.AccountDTO
  var security: SecurityDTO?
  var category: CategoryDTO?

  /// The schema marks none of these required, so a partial one is read as none.
  struct SecurityDTO: Decodable {
    var id: UUID?
    var ticker: String?
    var name: String?
  }

  struct CategoryDTO: Decodable {
    var name: String?
  }

  enum CodingKeys: String, CodingKey {
    case id, date, amount, currency, name, notes, qty, price, account, security, category
    case investmentActivityLabel = "investment_activity_label"
  }
}

/// The answer to `POST /api/v1/trades`: Sure describes the new entry with
/// its transaction schema, not its trade schema. Only that it has an
/// identifier is checked; the list is read again for the trade itself.
struct TradeCreatedDTO: Decodable {
  var id: UUID
}
