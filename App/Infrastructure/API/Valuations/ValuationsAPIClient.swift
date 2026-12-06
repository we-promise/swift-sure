import Foundation

struct ValuationsAPIClient {
  var transport: SureAPITransport

  /// Every value recorded for one account, newest first.
  func fetchAll(accountID: UUID) async throws -> [AccountValuation] {
    var page = 1
    var first: PaginationDTO?
    var valuations: [AccountValuation] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<ValuationCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "valuations"],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100"),
          URLQueryItem(name: "account_id", value: accountID.uuidString.lowercased())
        ]
      ))
      try response.pagination.validate(requestedPage: page, itemCount: response.valuations.count, first: first)
      first = first ?? response.pagination
      valuations += try response.valuations.map { try Self.map($0, accountID: accountID) }
      guard page < response.pagination.totalPages else {
        guard valuations.count == response.pagination.totalCount,
              Set(valuations.map(\.id)).count == valuations.count else { throw SureAPIError.decoding }
        return valuations.sorted { $0.date > $1.date }
      }
      page += 1
    }
  }

  /// Records a value. Sure answers 201, or 200 when that day already had one.
  func create(_ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    let notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
    let response = try await transport.send(APIRequest<ValuationDTO>(
      method: .post,
      pathComponents: ["api", "v1", "valuations"],
      body: ValuationWriteDTO(valuation: .init(
        accountID: accountID.uuidString.lowercased(), amount: draft.amount, date: draft.date,
        notes: notes.isEmpty ? nil : notes
      )),
      expectedStatusCodes: [200, 201]
    ))
    return try Self.map(response, accountID: accountID)
  }

  /// Corrects a recorded value. The note is always sent, so clearing it clears it.
  func update(id: UUID, _ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    let response = try await transport.send(APIRequest<ValuationDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "valuations", id.uuidString.lowercased()],
      body: ValuationWriteDTO(valuation: .init(
        accountID: nil, amount: draft.amount, date: draft.date,
        notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
      ))
    ))
    return try Self.map(response, accountID: accountID)
  }

  static func map(_ dto: ValuationDTO, accountID: UUID) throws -> AccountValuation {
    // A valuation of another account must never be shown under this one.
    guard dto.account.id == accountID, let currency = CurrencyCode(dto.currency),
          !dto.amount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw SureAPIError.decoding
    }
    let notes = dto.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
    return AccountValuation(
      id: dto.id, accountID: accountID, date: dto.date, currency: currency,
      amountText: dto.amount, amount: plainDecimal(dto.amount),
      notes: notes?.isEmpty == false ? notes : nil
    )
  }

  /// Reads the amount only when it is a bare number, the same shape the
  /// money endpoints use. Anything else is kept as text.
  private static func plainDecimal(_ text: String) -> Decimal? {
    guard text.range(
      of: #"^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?$"#, options: .regularExpression
    ) != nil else { return nil }
    return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
  }
}
