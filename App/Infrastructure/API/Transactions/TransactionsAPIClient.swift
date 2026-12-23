import Foundation

struct TransactionsAPIClient {
  var transport: SureAPITransport

  func fetchAll(query: TransactionQuery = TransactionQuery()) async throws -> [TransactionRecord] {
    var page = 1
    var expectedTotalCount: Int?
    var expectedTotalPages: Int?
    var records: [TransactionRecord] = []

    while true {
      try Task.checkCancellation()
      let request = APIRequest<TransactionCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "transactions"],
        queryItems: query.queryItems(page: page, perPage: 100)
      )
      let response = try await transport.send(request)
      try validate(
        response,
        requestedPage: page,
        expectedTotalCount: expectedTotalCount,
        expectedTotalPages: expectedTotalPages
      )
      if expectedTotalCount == nil {
        expectedTotalCount = response.pagination.totalCount
        expectedTotalPages = response.pagination.totalPages
      }
      records += try response.transactions.map(Self.map)
      guard page < response.pagination.totalPages else {
        guard records.count == response.pagination.totalCount else {
          throw SureAPIError.decoding
        }
        return records
      }
      page += 1
    }
  }

  /// How many transactions the server holds in all, from one small page.
  func totalCount() async throws -> Int {
    let request = APIRequest<TransactionCollectionDTO>(
      method: .get,
      pathComponents: ["api", "v1", "transactions"],
      queryItems: TransactionQuery().queryItems(page: 1, perPage: 1)
    )
    let response = try await transport.send(request)
    try validate(response, requestedPage: 1, expectedTotalCount: nil, expectedTotalPages: nil)
    return response.pagination.totalCount
  }

  func create(_ draft: TransactionDraft, accountID: UUID) async throws -> TransactionRecord {
    let response = try await transport.send(APIRequest<TransactionCollectionDTO.TransactionDTO>(
      method: .post,
      pathComponents: ["api", "v1", "transactions"],
      body: TransactionWriteDTO(transaction: .init(draft: draft, accountID: accountID)),
      expectedStatusCodes: [200, 201]
    ))
    return try Self.map(response)
  }

  func update(id: UUID, _ changes: TransactionUpdate) async throws -> TransactionRecord {
    try await patch(id: id, .init(changes: changes))
  }

  /// Moves a transaction to another category and leaves the rest of it alone.
  func setCategory(id: UUID, categoryID: UUID) async throws -> TransactionRecord {
    try await patch(id: id, .init(categoryID: categoryID))
  }

  /// Replaces a transaction's tags and leaves the rest of it alone. An empty
  /// list clears them.
  func setTags(id: UUID, tagIDs: [UUID]) async throws -> TransactionRecord {
    try await patch(id: id, .init(tagIDs: tagIDs))
  }

  /// Sets a transaction's merchant and leaves the rest of it alone.
  func setMerchant(id: UUID, merchantID: UUID) async throws -> TransactionRecord {
    try await patch(id: id, .init(merchantID: merchantID))
  }

  func delete(id: UUID) async throws {
    try await transport.send(APIRequest<Void>(
      method: .delete,
      pathComponents: ["api", "v1", "transactions", id.uuidString.lowercased()],
      expectedStatusCodes: [200, 204]
    ))
  }

  private func patch(id: UUID, _ fields: TransactionWriteDTO.Fields) async throws -> TransactionRecord {
    let response = try await transport.send(APIRequest<TransactionCollectionDTO.TransactionDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "transactions", id.uuidString.lowercased()],
      body: TransactionWriteDTO(transaction: fields)
    ))
    return try Self.map(response)
  }

  private func validate(
    _ collection: TransactionCollectionDTO,
    requestedPage: Int,
    expectedTotalCount: Int?,
    expectedTotalPages: Int?
  ) throws {
    let pagination = collection.pagination
    guard pagination.page == requestedPage,
          pagination.perPage > 0,
          pagination.perPage <= 100,
          pagination.totalCount >= 0,
          pagination.totalPages >= 0,
          collection.transactions.count <= pagination.perPage,
          expectedTotalCount == nil || pagination.totalCount == expectedTotalCount,
          expectedTotalPages == nil || pagination.totalPages == expectedTotalPages else {
      throw SureAPIError.decoding
    }

    let calculatedTotalPages = pagination.totalCount == 0
      ? 1
      : ((pagination.totalCount - 1) / pagination.perPage) + 1
    guard pagination.totalPages == calculatedTotalPages else {
      throw SureAPIError.decoding
    }
    if pagination.totalCount == 0 {
      guard requestedPage == 1, collection.transactions.isEmpty else {
        throw SureAPIError.decoding
      }
    } else {
      guard requestedPage <= pagination.totalPages,
            !collection.transactions.isEmpty else {
        throw SureAPIError.decoding
      }
    }
  }

  private static func map(_ dto: TransactionCollectionDTO.TransactionDTO) throws -> TransactionRecord {
    guard let currency = CurrencyCode(dto.currency),
          let classification = TransactionClassification(rawValue: dto.classification.lowercased()) else {
      throw SureAPIError.decoding
    }

    // The pinned serializer emits these exact signed minor units although the
    // generated OpenAPI currently documents only the formatted amount string.
    let signedMinorUnits: Int64
    if let value = dto.signedAmountCents {
      signedMinorUnits = value
    } else if let value = dto.amountCents {
      guard value != Int64.min else {
        throw SureAPIError.decoding
      }
      signedMinorUnits = classification == .income ? value : -value
    } else {
      throw SureAPIError.decoding
    }

    guard signedMinorUnits != Int64.min else {
      throw SureAPIError.decoding
    }
    switch classification {
    case .income:
      guard signedMinorUnits >= 0 else { throw SureAPIError.decoding }
    case .expense:
      guard signedMinorUnits <= 0 else { throw SureAPIError.decoding }
    }

    return TransactionRecord(
      id: dto.id,
      accountID: dto.account.id,
      accountName: dto.account.name,
      name: dto.name,
      categoryID: dto.category?.id,
      categoryName: dto.category?.name,
      merchantName: dto.merchant?.name,
      merchantLogoURL: MerchantLogoURL.parse(dto.merchant?.logoURL),
      date: dto.date,
      signedAmount: Money(minorUnits: signedMinorUnits, currency: currency),
      classification: classification,
      notes: dto.notes,
      tags: dto.tags.map(\.name),
      merchantID: dto.merchant?.id,
      tagIDs: dto.tags.map(\.id),
      storedMagnitude: try dto.amountDecimal.map(Self.storedMagnitude),
      isSplitParent: dto.splitParent == true,
      isTransfer: dto.transfer != nil,
      movesBetweenAccounts: dto.kind?.movesBetweenAccounts == true
    )
  }

  /// Sure's amount_decimal is the unrounded fixed-point entry amount. Its sign
  /// convention is the opposite of signed_amount_cents. Only the magnitude is edited.
  private static func storedMagnitude(_ text: String) throws -> Decimal {
    guard text.range(of: #"^-?[0-9]{1,15}(?:\.[0-9]{1,4})?\z"#, options: .regularExpression) != nil,
          let value = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")) else {
      throw SureAPIError.decoding
    }
    return abs(value)
  }
}
