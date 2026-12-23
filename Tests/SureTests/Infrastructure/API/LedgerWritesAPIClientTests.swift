import Foundation
import Testing
@testable import Sure

/// Contract: Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Transaction writes, categories and bills API")
struct LedgerWritesAPIClientTests {
  private let accountID = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  private let categoryID = UUID(uuidString: "00000000-0000-4000-8000-000000000201")!
  private let transactionID = UUID(uuidString: "00000000-0000-4000-8000-000000000301")!

  private var transactionJSON: String {
    """
    {"id":"\(transactionID.uuidString.lowercased())","date":"2026-08-27","amount":"$12.50","amount_cents":1250,
     "signed_amount_cents":-1250,"currency":"USD","name":"Cafe","notes":"With Sam","classification":"expense",
     "account":{"id":"\(accountID.uuidString.lowercased())","name":"Checking","account_type":"depository"},
     "category":{"id":"\(categoryID.uuidString.lowercased())","name":"Dining","color":"#fff","icon":"utensils"},
     "merchant":null,"tags":[],"created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
  }

  private func draft(categoryID: UUID?, notes: String) throws -> TransactionDraft {
    TransactionDraft(
      name: "Cafe", amount: Money(minorUnits: 1_250, currency: CurrencyCode("USD")!), classification: .expense,
      date: try LocalDate(year: 2026, month: 8, day: 27), categoryID: categoryID, notes: notes
    )
  }

  @Test("Creating posts a positive amount with its nature and maps the answer")
  func create() async throws {
    let stub = HTTPDataTransportStub([try .http(json: transactionJSON, status: 201)])
    let record = try await TransactionsAPIClient(transport: transport(stub))
      .create(try draft(categoryID: categoryID, notes: ""), accountID: accountID)

    #expect(record.id == transactionID)
    #expect(record.categoryID == categoryID)
    #expect(record.signedAmount.minorUnits == -1_250)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/transactions")
    let fields = try body(request, "transaction")
    #expect(fields["account_id"] as? String == accountID.uuidString.lowercased())
    #expect(fields["date"] as? String == "2026-08-27")
    #expect(fields["currency"] as? String == "USD")
    #expect((fields["amount"] as? NSNumber)?.decimalValue == Decimal(string: "12.5"))
    #expect(fields["nature"] as? String == "expense")
    #expect(fields["category_id"] as? String == categoryID.uuidString.lowercased())
    #expect(fields["notes"] == nil)
  }

  @Test("Create pairs the draft currency with its exact positive amount",
    arguments: ["EUR", "JPY", "KWD", "USD"], [TransactionClassification.expense, .income])
  func createCurrency(code: String, direction: TransactionClassification) async throws {
    struct Request: Decodable {
      struct Fields: Decodable {
        let amount: Decimal
        let currency: String?
        let nature: String
      }
      let transaction: Fields
    }

    let currency = try #require(CurrencyCode(code))
    var input = try draft(categoryID: nil, notes: "")
    input.amount = Money(minorUnits: 1_235, currency: currency)
    input.classification = direction
    let signed = direction == .expense ? -1_235 : 1_235
    let response = """
    {"id":"\(transactionID)","date":"2026-08-27","amount":"\(code) \(input.amount.decimalValue)",
     "amount_cents":1235,"signed_amount_cents":\(signed),"currency":"\(code)","name":"Cafe",
     "classification":"\(direction.rawValue)","tags":[],
     "account":{"id":"\(accountID)","name":"Checking","account_type":"depository"},
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
    let stub = HTTPDataTransportStub([try .http(json: response, status: 201)])
    let record = try await TransactionsAPIClient(transport: transport(stub)).create(input, accountID: accountID)
    let request = try #require(await stub.requests().first)
    let fields = try JSONDecoder().decode(Request.self, from: #require(request.httpBody)).transaction
    #expect(fields.currency == code)
    #expect(fields.amount == Decimal(1235) / Decimal(currency.minorUnitConversion))
    #expect(fields.nature == direction.rawValue)
    #expect(record.signedAmount == Money(minorUnits: Int64(signed), currency: currency))
    #expect(record.classification == direction)
    #expect(record.accountID == accountID)
  }

  @Test("A note-only PATCH preserves the unrounded amount and annotation permissions",
    arguments: [false, true], ["", #""split_parent":true,"#, #""transfer":{"id":"00000000-0000-4000-8000-000000000521"},"#])
  func noteOnly(income: Bool, flags: String) async throws {
    let direction: TransactionClassification = income ? .income : .expense
    let row = """
    {"id":"\(transactionID)","date":"2026-08-27","amount":"$12.35","amount_cents":1235,
     "currency":"USD","amount_decimal":"\(income ? "-" : "")12.3456","name":"Cafe",\(flags)
     "classification":"\(direction.rawValue)","tags":[],"notes":"Old",
     "account":{"id":"\(accountID)","name":"Checking","account_type":"depository"},
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
    let page = #"{"transactions":[\#(row)],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: page), try .http(json: row.replacingOccurrences(of: "Old", with: "New"))])
    let client = TransactionsAPIClient(transport: transport(stub))
    let record = try #require(try await client.fetchAll().first)
    let original = try FinancePresentationMapping.transaction(from: record)
    let codec = FinanceDataSnapshotCodec()
    let data = try codec.encode(FinanceDataSnapshot(serverURL: URL(string: "https://sure.example")!,
      connectionIdentity: "fixture", accounts: [], transactions: [original], budgets: [], insights: []))
    let saved = try #require(try codec.decode(data).transactions.first)
    #expect(saved.amount.minorUnits == 1235)
    #expect(saved.editingAmount == Decimal(string: "12.3456"))
    #expect(saved.permitsAmountChange == flags.isEmpty)
    let edit = try #require(TransactionUpdate(editing: saved, name: saved.merchant, amount: saved.editingAmount,
      classification: direction, date: saved.date, categoryID: nil, notes: "New", merchantID: nil, tagIDs: []))
    let confirmed = try await client.update(id: transactionID, edit)
    let request = try #require(await stub.requests().last)
    #expect(try body(request, "transaction") as? [String: String] == ["notes": "New"])
    #expect(confirmed.notes == "New")
    #expect(confirmed.storedMagnitude == saved.editingAmount)
    #expect(confirmed.classification == direction)
  }

  @Test("Intentional changes stay sparse and income keeps its sign")
  func deliberateEdit() async throws {
    var original = BillFixture.payment(1, day: 10, income: true)
    original.detail.storedMagnitude = Decimal(string: "12.3456")
    func changes(_ value: Decimal, _ kind: TransactionClassification, category: UUID? = nil) throws -> TransactionUpdate {
      try #require(TransactionUpdate(editing: original, name: original.merchant, amount: value, classification: kind,
        date: original.date, categoryID: category, notes: "", merchantID: nil, tagIDs: []))
    }
    #expect(try changes(original.editingAmount, .income) == TransactionUpdate())
    #expect(try changes(original.editingAmount, .expense) == TransactionUpdate(classification: .expense))
    #expect(try changes(original.editingAmount, .income, category: categoryID) == TransactionUpdate(categoryID: categoryID))
    let amount = try changes(13, .income)
    #expect(amount.amount?.decimalValue == 13)
    #expect(amount.classification == .income)
    original.detail.isSplitParent = true
    #expect(try changes(13, .expense) == TransactionUpdate())
  }

  @Test("Sure can reject a split child even for a note. Propagate validation without retrying.")
  func splitChild() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"error":"validation_failed"}"#, status: 422)])
    await #expect(throws: SureAPIError.validation) {
      _ = try await TransactionsAPIClient(transport: transport(stub)).update(id: transactionID, .init(notes: "New"))
    }
    #expect(await stub.requests().count == 1)
  }

  @Test("Clearing a note sends only the empty note")
  func updateClearsBlanks() async throws {
    let stub = HTTPDataTransportStub([try .http(json: transactionJSON)])
    _ = try await TransactionsAPIClient(transport: transport(stub))
      .update(id: transactionID, TransactionUpdate(notes: ""))

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/transactions/\(transactionID.uuidString.lowercased())")
    let fields = try body(request, "transaction")
    #expect(fields["notes"] as? String == "")
    #expect(fields.keys.sorted() == ["notes"])
    #expect(fields["currency"] == nil)
    #expect(fields["account_id"] == nil)
  }

  @Test("Moving to a category sends that field alone")
  func setCategory() async throws {
    let stub = HTTPDataTransportStub([try .http(json: transactionJSON)])
    _ = try await TransactionsAPIClient(transport: transport(stub))
      .setCategory(id: transactionID, categoryID: categoryID)

    let fields = try body(try #require(await stub.requests().first), "transaction")
    #expect(fields.keys.sorted() == ["category_id"])
  }

  @Test("Deleting sends DELETE and reports a missing transaction")
  func delete() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"message":"deleted"}"#),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    let client = TransactionsAPIClient(transport: transport(stub))
    try await client.delete(id: transactionID)
    #expect(await stub.requests().first?.httpMethod == "DELETE")
    await #expect(throws: SureAPIError.notFound) { try await client.delete(id: transactionID) }
  }

  @Test("A read-only key is refused as an authorization failure")
  func readOnlyKey() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)])
    await #expect(throws: SureAPIError.forbidden) {
      _ = try await TransactionsAPIClient(transport: transport(stub))
        .create(try draft(categoryID: nil, notes: ""), accountID: accountID)
    }
  }

  @Test("Categories are read across every page")
  func categories() async throws {
    func page(_ number: Int, _ name: String) -> String {
      """
      {"categories":[{"id":"00000000-0000-4000-8000-00000000020\(number)","name":"\(name)","color":"#fff","icon":"x",
        "subcategories_count":0,"created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}],
       "pagination":{"page":\(number),"per_page":1,"total_count":2,"total_pages":2}}
      """
    }
    let stub = HTTPDataTransportStub([try .http(json: page(1, "Dining")), try .http(json: page(2, "Rent"))])
    let categories = try await CategoriesAPIClient(transport: transport(stub)).fetchAll()
    #expect(categories.map(\.name) == ["Dining", "Rent"])
  }

  @Test("A page that contradicts the first is rejected")
  func categoriesShortPage() async throws {
    let json = #"{"categories":[],"pagination":{"page":1,"per_page":100,"total_count":3,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await CategoriesAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("All movement kinds remain distinguishable without a linked transfer",
        arguments: ["funds_movement", "cc_payment", "loan_payment", "investment_contribution", "standard", "one_time"])
  func movementKinds(_ kind: String) async throws {
    let row = transactionJSON.replacingOccurrences(of: #""name":"Cafe""#, with: #""name":"Cafe","kind":"\#(kind)""#)
    let page = #"{"transactions":[\#(row)],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: page)])
    let client = TransactionsAPIClient(transport: transport(stub))
    let record = try #require(try await client.fetchAll().first)
    let original = try FinancePresentationMapping.transaction(from: record)
    let codec = FinanceDataSnapshotCodec()
    let data = try codec.encode(FinanceDataSnapshot(serverURL: URL(string: "https://sure.example")!,
      connectionIdentity: "fixture", accounts: [], transactions: [original], budgets: [], insights: []))
    let saved = try #require(try codec.decode(data).transactions.first)
    #expect(saved.detail.movesBetweenAccounts == (kind != "standard" && kind != "one_time"))
    #expect(!saved.detail.isTransfer)
  }

  @Test("Repeating payments map amount, schedule, range and the merchant's name")
  func bills() async throws {
    let json = """
    {"recurring_transactions":[
      {"id":"00000000-0000-4000-8000-000000000401","amount":"$15.99","amount_cents":1599,"currency":"USD",
       "expected_day_of_month":5,"last_occurrence_date":"2026-07-05","next_expected_date":"2026-08-05",
       "status":"suggested","occurrence_count":4,"name":null,"manual":false,"autopay":true,
       "payment_url":"https://biller.example/pay","bill_type":"subscription","recurrence_rules":[],
       "expected_amount_min_cents":1499,"expected_amount_max_cents":1699,
       "account":{"id":"\(accountID.uuidString.lowercased())","name":"Checking","account_type":"depository"},
       "merchant":{"id":"00000000-0000-4000-8000-000000000501","name":"Streamly"},
       "created_at":"2026-07-05T10:00:00Z","updated_at":"2026-07-05T10:00:00Z"},
      {"id":"00000000-0000-4000-8000-000000000402","amount":"-$2,500.00","amount_cents":-250000,"currency":"USD",
       "expected_day_of_month":31,"last_occurrence_date":"2026-07-31","next_expected_date":"2026-08-14",
       "status":"active","occurrence_count":0,"name":"Salary","manual":true,"bill_type":"something_new",
       "recurrence_rules":[{"frequency":"weekly","interval":2}],
       "created_at":"2026-07-05T10:00:00Z","updated_at":"2026-07-05T10:00:00Z"}],
     "pagination":{"page":1,"per_page":100,"total_count":2,"total_pages":1}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    let bills = try await RecurringTransactionsAPIClient(transport: transport(stub)).fetchAll()

    #expect(bills[0].name == "Streamly")
    #expect(bills[0].merchantID == UUID(uuidString: "00000000-0000-4000-8000-000000000501"))
    #expect(bills[0].merchantName == "Streamly")
    #expect(bills[0].status == .suggested)
    #expect(bills[0].amount.minorUnits == 1_599)
    #expect(bills[0].amountRange == 1_499...1_699)
    #expect(bills[0].isMonthly && bills[0].autopay && !bills[0].isIncome)
    #expect(bills[0].paymentURL?.host() == "biller.example")
    #expect(bills[0].accountID == accountID)
    #expect(bills[1].kind == .other)
    #expect(bills[1].isIncome)
    #expect(bills[1].amount.minorUnits == 250_000)
    #expect(!bills[1].isMonthly)
  }

  @Test("A bill entered by hand is posted active, with both ends of its cycle")
  func createBill() async throws {
    let json = """
    {"id":"00000000-0000-4000-8000-000000000401","amount":"$42.00","amount_cents":4200,"currency":"USD",
     "expected_day_of_month":20,"last_occurrence_date":"2026-07-20","next_expected_date":"2026-08-20",
     "status":"active","occurrence_count":0,"name":"Gym","manual":true,"autopay":true,
     "created_at":"2026-08-15T10:00:00Z","updated_at":"2026-08-15T10:00:00Z"}
    """
    let stub = HTTPDataTransportStub([try .http(json: json, status: 201)])
    let bill = try await RecurringTransactionsAPIClient(transport: transport(stub)).create(BillDraft(
      name: "Gym", amount: Money(minorUnits: 4_200, currency: CurrencyCode("USD")!), dayOfMonth: 20,
      accountID: accountID, autopay: true,
      lastOccurrenceDate: try LocalDate(year: 2026, month: 7, day: 20),
      nextExpectedDate: try LocalDate(year: 2026, month: 8, day: 20)
    ))

    #expect(bill.name == "Gym")
    #expect(bill.status == .active)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/recurring_transactions")
    let fields = try body(request, "recurring_transaction")
    #expect(fields["account_id"] as? String == accountID.uuidString.lowercased())
    #expect((fields["amount"] as? NSNumber)?.decimalValue == 42)
    #expect(fields["currency"] as? String == "USD")
    #expect(fields["expected_day_of_month"] as? Int == 20)
    #expect(fields["last_occurrence_date"] as? String == "2026-07-20")
    #expect(fields["next_expected_date"] as? String == "2026-08-20")
    #expect(fields["status"] as? String == "active")
    #expect(fields["manual"] as? Bool == true)
    #expect(fields["autopay"] as? Bool == true)
  }

  @Test("An unknown status is not guessed at")
  func billUnknownStatus() async throws {
    let json = """
    {"recurring_transactions":[{"id":"00000000-0000-4000-8000-000000000401","amount":"$1","amount_cents":100,
      "currency":"USD","expected_day_of_month":5,"last_occurrence_date":"2026-07-05","next_expected_date":"2026-08-05",
      "status":"mystery","occurrence_count":1,"manual":false,"created_at":"2026-07-05T10:00:00Z",
      "updated_at":"2026-07-05T10:00:00Z"}],
     "pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await RecurringTransactionsAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("Tracking and stopping patch the status", arguments: [(true, "active"), (false, "inactive")])
  func setTracked(tracked: Bool, status: String) async throws {
    let stub = HTTPDataTransportStub([try .http(json: "{}")])
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000401")!
    try await RecurringTransactionsAPIClient(transport: transport(stub)).setTracked(tracked, id: id)

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/recurring_transactions/\(id.uuidString.lowercased())")
    #expect(try body(request, "recurring_transaction")["status"] as? String == status)
  }

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }

  private func body(_ request: URLRequest, _ key: String) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
    return try #require(object?[key] as? [String: Any])
  }
}
