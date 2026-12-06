import Foundation

/// The body of `POST /api/v1/trades` and `PATCH /api/v1/trades/:id`. Fields
/// left nil are not sent.
struct TradeWriteDTO: Encodable {
  var trade: Fields

  struct Fields: Encodable {
    var accountID: String?
    var date: LocalDate?
    /// Always positive; `type` carries the direction.
    var qty: Decimal?
    var price: Decimal?
    var type: String?
    var securityID: String?
    var ticker: String?
    var notes: String?

    enum CodingKeys: String, CodingKey {
      case date, qty, price, type, ticker, notes
      case accountID = "account_id"
      case securityID = "security_id"
    }
  }
}

extension TradeWriteDTO.Fields {
  init(draft: TradeDraft) {
    accountID = draft.accountID.uuidString.lowercased()
    date = draft.date
    qty = draft.quantity
    price = draft.price
    type = draft.side.rawValue
    switch draft.security {
    case .known(let id): securityID = id.uuidString.lowercased()
    case .ticker(let symbol): ticker = symbol
    }
  }

  init(change: TradeChange) {
    date = change.date
    notes = change.notes
    if let terms = change.terms {
      qty = terms.quantity
      price = terms.price
      type = terms.side.rawValue
    }
  }
}
