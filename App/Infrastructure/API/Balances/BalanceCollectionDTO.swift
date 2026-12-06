import Foundation

/// `GET /api/v1/balances`. Only the fields the app shows are read; the
/// flows that make up a day's change are left to Sure.
struct BalanceCollectionDTO: Decodable {
  var balances: [BalanceDTO]
  var pagination: PaginationDTO
}

struct BalanceDTO: Decodable {
  var id: UUID
  var date: LocalDate
  var currency: String
  var balanceCents: Int64
  var account: AccountDTO

  struct AccountDTO: Decodable {
    var id: UUID
  }

  enum CodingKeys: String, CodingKey {
    case id, date, currency, account
    case balanceCents = "balance_cents"
  }
}
