import Foundation

/// The body of `POST` and `PATCH /api/v1/transactions`. Fields left nil are
/// not sent, so the server keeps what it has.
struct TransactionWriteDTO: Encodable {
  var transaction: Fields

  struct Fields: Encodable {
    var accountID: UUID?
    var date: LocalDate?
    /// Always positive; `nature` carries the direction.
    var amount: Decimal?
    var currency: String?
    var name: String?
    var nature: String?
    var notes: String?
    var categoryID: UUID?
    /// An edit sends an empty category as `null` to clear it. Left out, the
    /// old category would stay.
    var clearsCategory = false
    /// Left out, the old merchant stays. The pinned contract has no way to
    /// clear one.
    var merchantID: UUID?
    /// Left out, the old tags stay; `[]` clears them.
    var tagIDs: [UUID]?

    enum CodingKeys: String, CodingKey {
      case accountID = "account_id"
      case date, amount, currency, name, nature, notes
      case categoryID = "category_id"
      case merchantID = "merchant_id"
      case tagIDs = "tag_ids"
    }

    func encode(to encoder: any Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encodeIfPresent(accountID?.uuidString.lowercased(), forKey: .accountID)
      try container.encodeIfPresent(date, forKey: .date)
      try container.encodeIfPresent(amount, forKey: .amount)
      try container.encodeIfPresent(currency, forKey: .currency)
      try container.encodeIfPresent(name, forKey: .name)
      try container.encodeIfPresent(nature, forKey: .nature)
      try container.encodeIfPresent(notes, forKey: .notes)
      if let categoryID {
        try container.encode(categoryID.uuidString.lowercased(), forKey: .categoryID)
      } else if clearsCategory {
        try container.encodeNil(forKey: .categoryID)
      }
      try container.encodeIfPresent(merchantID?.uuidString.lowercased(), forKey: .merchantID)
      try container.encodeIfPresent(tagIDs?.map { $0.uuidString.lowercased() }, forKey: .tagIDs)
    }
  }
}

extension TransactionWriteDTO.Fields {
  /// - Parameter isEdit: an edit also clears a blank note and category.
  init(draft: TransactionDraft, accountID: UUID?, isEdit: Bool) {
    self.accountID = accountID
    date = draft.date
    amount = draft.amount.decimalValue
    // Without an explicit currency Sure uses the family's currency on create.
    currency = isEdit ? nil : draft.amount.currency.rawValue
    name = draft.name
    nature = draft.classification.rawValue
    notes = draft.notes.isEmpty && !isEdit ? nil : draft.notes
    categoryID = draft.categoryID
    clearsCategory = isEdit
    merchantID = draft.merchantID
    tagIDs = draft.tagIDs
  }
}
