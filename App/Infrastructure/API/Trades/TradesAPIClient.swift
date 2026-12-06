import Foundation

struct TradesAPIClient {
  var transport: SureAPITransport

  /// Every trade dated on or after `start`, across every page, newest first.
  func fetchAll(accountID: UUID?, from start: LocalDate) async throws -> [Trade] {
    var query = [URLQueryItem(name: "start_date", value: start.iso8601String)]
    if let accountID {
      query.append(URLQueryItem(name: "account_id", value: accountID.uuidString.lowercased()))
    }
    let rows = try await transport.investmentPages(TradeCollectionDTO.self, path: "trades", query: query)
    guard Set(rows.map(\.id)).count == rows.count else { throw SureAPIError.decoding }
    return try rows.map(Self.map).sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
  }

  func create(_ draft: TradeDraft) async throws {
    _ = try await transport.send(APIRequest<TradeCreatedDTO>(
      method: .post,
      pathComponents: ["api", "v1", "trades"],
      body: TradeWriteDTO(trade: .init(draft: draft)),
      expectedStatusCodes: [201]
    ))
  }

  func update(id: UUID, _ change: TradeChange) async throws -> Trade {
    let response = try await transport.send(APIRequest<TradeDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "trades", id.uuidString.lowercased()],
      body: TradeWriteDTO(trade: .init(change: change))
    ))
    return try Self.map(response)
  }

  func delete(id: UUID) async throws {
    try await transport.send(APIRequest<Void>(
      method: .delete,
      pathComponents: ["api", "v1", "trades", id.uuidString.lowercased()],
      expectedStatusCodes: [200]
    ))
  }

  static func map(_ dto: TradeDTO) throws -> Trade {
    guard let quantity = PlainDecimal.parse(dto.qty), let currency = CurrencyCode(dto.currency) else {
      throw SureAPIError.decoding
    }
    let notes = dto.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
    var security: Trade.SecurityReference?
    if let id = dto.security?.id, let ticker = dto.security?.ticker {
      security = Trade.SecurityReference(id: id, ticker: ticker, name: dto.security?.name)
    }
    return Trade(
      id: dto.id, date: dto.date, name: dto.name, amount: dto.amount, currency: currency,
      quantity: quantity, price: dto.price, notes: notes?.isEmpty == false ? notes : nil,
      activityLabel: dto.investmentActivityLabel,
      accountID: dto.account.id, accountName: dto.account.name,
      security: security, categoryName: dto.category?.name
    )
  }
}
