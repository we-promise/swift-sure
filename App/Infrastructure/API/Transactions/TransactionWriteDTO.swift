import Foundation

/// The body of `POST` and `PATCH /api/v1/transactions`. Fields left nil are
/// not sent, so the server keeps what it has.
struct TransactionWriteDTO: Encodable {
  var transaction: Fields

  struct Fields: Encodable {
    var accountID: UUID?
    var externalID: UUID?
    var date: LocalDate?
    /// Always positive; `nature` carries the direction.
    var amount: Decimal?
    var currency: String?
    var name: String?
    var nature: String?
    var notes: String?
    var categoryID: UUID?
    /// Left out, the old merchant stays. The pinned contract has no way to
    /// clear one.
    var merchantID: UUID?
    /// Left out, the old tags stay; `[]` clears them.
    var tagIDs: [UUID]?

    enum CodingKeys: String, CodingKey {
      case accountID = "account_id"
      case externalID = "external_id"
      case source
      case date, amount, currency, name, nature, notes
      case categoryID = "category_id"
      case merchantID = "merchant_id"
      case tagIDs = "tag_ids"
    }

    func encode(to encoder: any Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encodeIfPresent(accountID?.uuidString.lowercased(), forKey: .accountID)
      if let externalID {
        try container.encode(externalID.uuidString.lowercased(), forKey: .externalID)
        try container.encode("swift-sure", forKey: .source)
      }
      try container.encodeIfPresent(date, forKey: .date)
      try container.encodeIfPresent(amount, forKey: .amount)
      try container.encodeIfPresent(currency, forKey: .currency)
      try container.encodeIfPresent(name, forKey: .name)
      try container.encodeIfPresent(nature, forKey: .nature)
      try container.encodeIfPresent(notes, forKey: .notes)
      try container.encodeIfPresent(categoryID?.uuidString.lowercased(), forKey: .categoryID)
      try container.encodeIfPresent(merchantID?.uuidString.lowercased(), forKey: .merchantID)
      try container.encodeIfPresent(tagIDs?.map { $0.uuidString.lowercased() }, forKey: .tagIDs)
    }
  }
}

extension TransactionWriteDTO.Fields {
  init(draft: TransactionDraft, accountID: UUID, externalID: UUID) {
    self.externalID = externalID
    self.accountID = accountID
    date = draft.date
    amount = draft.amount.decimalValue
    // Without an explicit currency Sure uses the family's currency on create.
    currency = draft.amount.currency.rawValue
    name = draft.name
    nature = draft.classification.rawValue
    notes = draft.notes.isEmpty ? nil : draft.notes
    categoryID = draft.categoryID
    merchantID = draft.merchantID
    tagIDs = draft.tagIDs
  }

  init(changes: TransactionUpdate) {
    date = changes.date
    amount = changes.amount?.decimalValue
    name = changes.name
    nature = changes.classification?.rawValue
    notes = changes.notes
    categoryID = changes.categoryID
    merchantID = changes.merchantID
    tagIDs = changes.tagIDs
  }
}
