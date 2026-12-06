import Foundation

struct TransferTransactionSideDTO: Decodable {
  var id: UUID
  var entryID: UUID
  var date: LocalDate
  /// Signed, in the currency's minor units.
  var amountCents: Int64
  var currency: String
  var name: String
  var kind: String
  var account: AccountDTO

  struct AccountDTO: Decodable {
    var id: UUID
    var name: String
    var accountType: String?

    enum CodingKeys: String, CodingKey {
      case id, name
      case accountType = "account_type"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, date, currency, name, kind, account
    case entryID = "entry_id"
    case amountCents = "amount_cents"
  }
}
