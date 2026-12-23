import Foundation

struct RecurringTransactionsAPIClient {
  var transport: SureAPITransport

  func fetchAll() async throws -> [Bill] {
    var page = 1
    var first: PaginationDTO?
    var bills: [Bill] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<RecurringTransactionCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "recurring_transactions"],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ],
        forbiddenResponse: .featureUnavailable
      ))
      try response.pagination.validate(
        requestedPage: page, itemCount: response.recurringTransactions.count, first: first
      )
      first = first ?? response.pagination
      bills += try response.recurringTransactions.map(Self.map)
      guard page < response.pagination.totalPages else {
        guard bills.count == response.pagination.totalCount else { throw SureAPIError.decoding }
        return bills
      }
      page += 1
    }
  }

  func create(_ draft: BillDraft) async throws -> Bill {
    let response = try await transport.send(APIRequest<RecurringTransactionDTO>(
      method: .post,
      pathComponents: ["api", "v1", "recurring_transactions"],
      body: RecurringTransactionCreateDTO(recurringTransaction: .init(
        accountID: draft.accountID.uuidString.lowercased(),
        name: draft.name,
        amount: draft.amount.decimalValue,
        currency: draft.amount.currency.rawValue,
        expectedDayOfMonth: draft.dayOfMonth,
        lastOccurrenceDate: draft.lastOccurrenceDate,
        nextExpectedDate: draft.nextExpectedDate,
        autopay: draft.autopay
      )),
      expectedStatusCodes: [201]
    ))
    return try Self.map(response)
  }

  /// Tracks a repeating payment as a bill, or stops tracking it.
  func setTracked(_ tracked: Bool, id: UUID) async throws {
    // Sure answers with the record; only that it worked matters here.
    try await transport.send(APIRequest<Void>(
      method: .patch,
      pathComponents: ["api", "v1", "recurring_transactions", id.uuidString.lowercased()],
      body: RecurringTransactionStatusDTO(recurringTransaction: .init(status: tracked ? "active" : "inactive")),
      expectedStatusCodes: [200],
      forbiddenResponse: .authorization
    ))
  }

  /// Changes the fields Sure lets a client change and answers with the bill
  /// as the server now has it.
  func update(id: UUID, _ changes: BillChanges) async throws -> Bill {
    let response = try await transport.send(APIRequest<RecurringTransactionDTO>(
      method: .patch,
      pathComponents: ["api", "v1", "recurring_transactions", id.uuidString.lowercased()],
      body: RecurringTransactionUpdateDTO(recurringTransaction: .init(
        expectedDayOfMonth: changes.dayOfMonth,
        nextExpectedDate: changes.nextExpectedDate,
        paymentURL: changes.paymentLink,
        autopay: changes.autopay,
        notes: changes.notes
      )),
      expectedStatusCodes: [200],
      forbiddenResponse: .authorization
    ))
    return try Self.map(response)
  }

  func delete(id: UUID) async throws {
    // Sure answers with a message; only that it worked matters here.
    try await transport.send(APIRequest<Void>(
      method: .delete,
      pathComponents: ["api", "v1", "recurring_transactions", id.uuidString.lowercased()],
      expectedStatusCodes: [200],
      forbiddenResponse: .authorization
    ))
  }

  private static func map(_ dto: RecurringTransactionDTO) throws -> Bill {
    guard let currency = CurrencyCode(dto.currency),
          let status = Bill.Status(rawValue: dto.status),
          dto.amountCents != Int64.min,
          (1...31).contains(dto.expectedDayOfMonth) else {
      throw SureAPIError.decoding
    }
    // A newer server may name a kind this build does not know.
    let kind = dto.billType.flatMap(Bill.Kind.init(rawValue:)) ?? .other
    let usual = abs(dto.amountCents)
    let low = dto.expectedAmountMinCents.map { $0 == Int64.min ? usual : abs($0) } ?? usual
    let high = dto.expectedAmountMaxCents.map { $0 == Int64.min ? usual : abs($0) } ?? usual
    let rules = dto.recurrenceRules ?? []
    // Sure leaves the name empty when the bill is known by its merchant.
    let name = dto.name.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
    let notes = dto.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
    let paymentURL = dto.paymentURL.flatMap(URL.init(string:)).flatMap { url in
      url.scheme == "https" || url.scheme == "http" ? url : nil
    }
    return Bill(
      id: dto.id,
      name: name ?? dto.merchant?.name ?? String(localized: "Unnamed"),
      amount: Money(minorUnits: usual, currency: currency),
      status: status,
      kind: kind,
      // Sure writes money coming in as a negative amount.
      isIncome: kind == .income || dto.amountCents < 0,
      expectedDayOfMonth: dto.expectedDayOfMonth,
      nextExpectedDate: dto.nextExpectedDate,
      // No rules at all is the older form of monthly.
      isMonthly: rules.isEmpty || (rules.count == 1 && rules[0].frequency == "monthly" && (rules[0].interval ?? 1) == 1),
      autopay: dto.autopay ?? false,
      notes: notes?.isEmpty == false ? notes : nil,
      paymentURL: paymentURL,
      accountID: dto.account?.id,
      accountName: dto.account?.name,
      merchantID: dto.merchant?.id,
      merchantName: dto.merchant?.name,
      amountRange: min(low, high, usual)...max(low, high, usual),
      occurrenceCount: dto.occurrenceCount
    )
  }
}
