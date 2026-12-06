import Foundation

/// `GET /api/v1/valuations`.
struct ValuationCollectionDTO: Decodable {
  var valuations: [ValuationDTO]
  var pagination: PaginationDTO
}

struct ValuationDTO: Decodable {
  var id: UUID
  var date: LocalDate
  var amount: String
  var currency: String
  var notes: String?
  var kind: String
  var account: AccountDTO

  struct AccountDTO: Decodable {
    var id: UUID
  }
}

/// The body of `POST /api/v1/valuations` and `PATCH /api/v1/valuations/:id`.
/// Sure wants `amount` and `date` together on an edit, so both are always sent.
struct ValuationWriteDTO: Encodable {
  var valuation: Fields

  struct Fields: Encodable {
    /// Sent when creating; an edit cannot move a valuation to another account.
    var accountID: String?
    var amount: Decimal
    var date: LocalDate
    var notes: String?

    enum CodingKeys: String, CodingKey {
      case amount, date, notes
      case accountID = "account_id"
    }

    func encode(to encoder: any Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encodeIfPresent(accountID, forKey: .accountID)
      try container.encode(amount, forKey: .amount)
      try container.encode(date, forKey: .date)
      try container.encodeIfPresent(notes, forKey: .notes)
    }
  }
}
