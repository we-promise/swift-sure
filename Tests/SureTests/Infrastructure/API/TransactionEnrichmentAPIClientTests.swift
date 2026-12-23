import Foundation
import Testing
@testable import Sure

/// Contract: Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`
/// (`Tag`, `TagDetail`, `MerchantDetail`, `CategoryCreateRequest`, `TransferDecision`,
/// `RejectedTransfer` and the transaction write body's `tag_ids` and `merchant_id`).
@Suite("Tags, merchants, new categories and transfers API")
struct TransactionEnrichmentAPIClientTests {
  private let accountID = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  private let transactionID = UUID(uuidString: "00000000-0000-4000-8000-000000000301")!
  private let merchantID = UUID(uuidString: "00000000-0000-4000-8000-000000000501")!
  private let workTag = UUID(uuidString: "00000000-0000-4000-8000-000000000601")!
  private let tripTag = UUID(uuidString: "00000000-0000-4000-8000-000000000602")!

  private func lower(_ id: UUID) -> String { id.uuidString.lowercased() }

  private func tagJSON(_ id: UUID, _ name: String) -> String {
    """
    {"id":"\(lower(id))","name":"\(name)","color":"#e99537",
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
  }

  private var transactionJSON: String {
    """
    {"id":"\(lower(transactionID))","date":"2026-08-27","amount":"$12.50","amount_cents":1250,
     "signed_amount_cents":-1250,"currency":"USD","name":"Cafe","notes":null,"classification":"expense",
     "account":{"id":"\(lower(accountID))","name":"Checking","account_type":"depository"},
     "category":null,"merchant":{"id":"\(lower(merchantID))","name":"Blue Bottle"},
     "tags":[{"id":"\(lower(workTag))","name":"Work","color":"#e99537"},
             {"id":"\(lower(tripTag))","name":"Trip","color":"#4da568"}],
     "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
  }

  // MARK: Tags

  @Test("Tags are read from one unpaginated array")
  func tags() async throws {
    let stub = HTTPDataTransportStub([try .http(json: "[\(tagJSON(workTag, "Work")),\(tagJSON(tripTag, "Trip"))]")])
    let tags = try await TagsAPIClient(transport: transport(stub)).fetchAll()

    #expect(tags == [TransactionTag(id: workTag, name: "Work"), TransactionTag(id: tripTag, name: "Trip")])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/tags")
  }

  @Test("No tags is an empty list, and a tag without a name fails the read")
  func tagsEmptyAndMalformed() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: "[]"),
      try .http(json: ##"[{"id":"00000000-0000-4000-8000-000000000601","color":"#fff"}]"##)
    ])
    let client = TagsAPIClient(transport: transport(stub))
    #expect(try await client.fetchAll().isEmpty)
    await #expect(throws: (any Error).self) { _ = try await client.fetchAll() }
  }

  @Test("Creating a tag posts its name alone and maps the answer")
  func createTag() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: tagJSON(workTag, "Work"), status: 201),
      try .http(json: #"{"error":"validation_failed","message":"Name has already been taken"}"#, status: 422)
    ])
    let client = TagsAPIClient(transport: transport(stub))
    #expect(try await client.create(name: "Work") == TransactionTag(id: workTag, name: "Work"))

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/tags")
    #expect(try body(request, "tag") as? [String: String] == ["name": "Work"])
    await #expect(throws: SureAPIError.validation) { _ = try await client.create(name: "Work") }
  }

  @Test("Renaming a tag patches its name and reports a missing tag")
  func renameTag() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: tagJSON(workTag, "Office")),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    let client = TagsAPIClient(transport: transport(stub))
    #expect(try await client.rename(id: workTag, name: "Office").name == "Office")

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/tags/\(lower(workTag))")
    #expect(try body(request, "tag") as? [String: String] == ["name": "Office"])
    await #expect(throws: SureAPIError.notFound) { _ = try await client.rename(id: workTag, name: "Office") }
  }

  @Test("Deleting a tag sends DELETE, takes 204, and a read-only key is refused")
  func deleteTag() async throws {
    let stub = HTTPDataTransportStub([
      try .http(status: 204),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)
    ])
    let client = TagsAPIClient(transport: transport(stub))
    try await client.delete(id: workTag)

    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "DELETE")
    #expect(request.url?.path == "/api/v1/tags/\(lower(workTag))")
    await #expect(throws: SureAPIError.forbidden) { try await client.delete(id: workTag) }
  }

  // MARK: Merchants

  @Test("Merchants are read from one unpaginated array")
  func merchants() async throws {
    let json = """
    [{"id":"\(lower(merchantID))","name":"Blue Bottle","type":"FamilyMerchant","logo_url":"https://sure.example/api/v1/merchants/\(lower(merchantID))/logo?v=fixture-checksum",
      "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}]
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    let merchants = try await MerchantsAPIClient(transport: transport(stub)).fetchAll()

    #expect(merchants == [TransactionMerchant(id: merchantID, name: "Blue Bottle", logoURL: URL(string: "https://sure.example/api/v1/merchants/\(lower(merchantID))/logo?v=fixture-checksum"))])
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/merchants")
  }

  @Test("A merchant missing a required field fails the read, as does a rejected sign-in")
  func merchantsFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"[{"id":"00000000-0000-4000-8000-000000000501","name":"Blue Bottle"}]"#),
      try .http(json: #"{"error":"unauthorized"}"#, status: 401)
    ])
    let client = MerchantsAPIClient(transport: transport(stub))
    await #expect(throws: (any Error).self) { _ = try await client.fetchAll() }
    await #expect(throws: SureAPIError.unauthorized) { _ = try await client.fetchAll() }
  }

  // MARK: Categories

  @Test("Creating a category posts its name alone and maps the answer")
  func createCategory() async throws {
    let json = """
    {"id":"00000000-0000-4000-8000-000000000201","name":"Pets","color":"#6172F3","icon":"paw-print",
     "parent":null,"subcategories_count":0,"created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}
    """
    let stub = HTTPDataTransportStub([try .http(json: json, status: 201)])
    let category = try await CategoriesAPIClient(transport: transport(stub)).create(name: "Pets")

    #expect(category.name == "Pets")
    #expect(category.id == UUID(uuidString: "00000000-0000-4000-8000-000000000201"))
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/categories")
    #expect(try body(request, "category") as? [String: String] == ["name": "Pets"])
  }

  @Test("A taken name, a read-only key and a malformed answer each fail in their own way")
  func createCategoryFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"error":"validation_failed","message":"Name has already been taken"}"#, status: 422),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"name":"Pets"}"#, status: 201)
    ])
    let client = CategoriesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.validation) { _ = try await client.create(name: "Pets") }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.create(name: "Pets") }
    await #expect(throws: (any Error).self) { _ = try await client.create(name: "Pets") }
  }

  // MARK: Tags and merchant on a transaction

  @Test("A transaction carries its merchant's and tags' identifiers")
  func transactionMapping() async throws {
    let stub = HTTPDataTransportStub([try .http(json: transactionJSON)])
    let record = try await TransactionsAPIClient(transport: transport(stub)).setTags(id: transactionID, tagIDs: [workTag, tripTag])

    #expect(record.merchantID == merchantID)
    #expect(record.merchantName == "Blue Bottle")
    #expect(record.tags == ["Work", "Trip"])
    #expect(record.tagIDs == [workTag, tripTag])
    let detail = try FinancePresentationMapping.transaction(from: record).detail
    #expect(detail.merchantID == merchantID)
    #expect(detail.tagIDs == [workTag, tripTag])
  }

  @Test("Setting tags sends that field alone; an empty list clears them")
  func setTags() async throws {
    let stub = HTTPDataTransportStub([try .http(json: transactionJSON), try .http(json: transactionJSON)])
    let client = TransactionsAPIClient(transport: transport(stub))
    _ = try await client.setTags(id: transactionID, tagIDs: [workTag, tripTag])
    _ = try await client.setTags(id: transactionID, tagIDs: [])

    let requests = await stub.requests()
    #expect(requests[0].httpMethod == "PATCH")
    #expect(requests[0].url?.path == "/api/v1/transactions/\(lower(transactionID))")
    let fields = try body(requests[0], "transaction")
    #expect(fields.keys.sorted() == ["tag_ids"])
    #expect(fields["tag_ids"] as? [String] == [lower(workTag), lower(tripTag)])
    #expect(try body(requests[1], "transaction")["tag_ids"] as? [String] == [])
  }

  @Test("Setting a merchant sends that field alone and reports a missing transaction")
  func setMerchant() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: transactionJSON),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    let client = TransactionsAPIClient(transport: transport(stub))
    _ = try await client.setMerchant(id: transactionID, merchantID: merchantID)

    let fields = try body(try #require(await stub.requests().first), "transaction")
    #expect(fields as? [String: String] == ["merchant_id": lower(merchantID)])
    await #expect(throws: SureAPIError.notFound) {
      _ = try await client.setMerchant(id: transactionID, merchantID: merchantID)
    }
  }

  @Test("An edit sends a merchant and tags only when the draft carries them")
  func draftCarriesMerchantAndTags() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: transactionJSON), try .http(json: transactionJSON), try .http(json: transactionJSON, status: 201)
    ])
    let client = TransactionsAPIClient(transport: transport(stub))
    var draft = TransactionDraft(
      name: "Cafe", amount: Money(minorUnits: 1_250, currency: CurrencyCode("USD")!), classification: .expense,
      date: try LocalDate(year: 2026, month: 8, day: 27), categoryID: nil, notes: ""
    )
    _ = try await client.update(id: transactionID, TransactionUpdate(notes: "Changed"))
    draft.merchantID = merchantID
    _ = try await client.update(id: transactionID, TransactionUpdate(merchantID: merchantID, tagIDs: []))
    draft.tagIDs = [workTag]
    _ = try await client.create(draft, accountID: accountID, externalID: BillFixture.id(901))

    let requests = await stub.requests()
    let untouched = try body(requests[0], "transaction")
    #expect(untouched["merchant_id"] == nil)
    #expect(untouched["tag_ids"] == nil)
    let changed = try body(requests[1], "transaction")
    #expect(changed["merchant_id"] as? String == lower(merchantID))
    #expect(changed["tag_ids"] as? [String] == [])
    let created = try body(requests[2], "transaction")
    #expect(created["merchant_id"] as? String == lower(merchantID))
    #expect(created["tag_ids"] as? [String] == [lower(workTag)])
  }

  // MARK: Transfers

  private func side(_ number: Int, cents: Int, account: String) -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000070\(number)","entry_id":"00000000-0000-4000-8000-00000000080\(number)",
     "date":"2026-08-1\(number)","amount":"$250.00","amount_cents":\(cents),"currency":"USD","name":"Transfer",
     "kind":"funds_movement","account":{"id":"00000000-0000-4000-8000-00000000010\(number)","name":"\(account)",
     "account_type":"depository"}}
    """
  }

  private func transferJSON(_ number: Int, status: String, type: String = "transfer", notes: String = "null") -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000090\(number)","status":"\(status)","date":"2026-08-1\(number)",
     "amount":"$250.00","amount_cents":25000,"currency":"USD","transfer_type":"\(type)","notes":\(notes),
     "source_fee_amount":null,"source_fee_currency":null,"destination_fee_amount":null,
     "destination_fee_currency":null,
     "inflow_transaction":\(side(2, cents: -25000, account: "Savings")),
     "outflow_transaction":\(side(1, cents: 25000, account: "Checking")),
     "created_at":"2026-08-11T10:00:00Z","updated_at":"2026-08-11T10:00:00Z"}
    """
  }

  @Test("Transfers are read across every page, with both sides and exact amounts")
  func transfers() async throws {
    func page(_ number: Int, _ transfer: String) -> String {
      #"{"transfers":[\#(transfer)],"pagination":{"page":\#(number),"per_page":1,"total_count":2,"total_pages":2}}"#
    }
    let stub = HTTPDataTransportStub([
      try .http(json: page(1, transferJSON(1, status: "confirmed", notes: #""  Rainy day  ""#))),
      try .http(json: page(2, transferJSON(2, status: "pending", type: "loan_payment")))
    ])
    let transfers = try await TransfersAPIClient(transport: transport(stub)).fetchTransfers()

    #expect(transfers.map(\.status) == [.confirmed, .pending])
    #expect(transfers.map(\.kind) == [.transfer, .loanPayment])
    #expect(transfers[0].amount == Money(minorUnits: 25_000, currency: CurrencyCode("USD")!))
    #expect(try transfers[0].date == LocalDate(year: 2026, month: 8, day: 11))
    #expect(transfers[0].notes == "Rainy day")
    #expect(transfers[1].notes == nil)
    #expect(transfers[0].outflow.accountName == "Checking")
    #expect(transfers[0].outflow.signedAmount.minorUnits == 25_000)
    #expect(transfers[0].inflow.accountName == "Savings")
    #expect(transfers[0].inflow.signedAmount.minorUnits == -25_000)

    let requests = await stub.requests()
    #expect(requests.map(\.httpMethod) == ["GET", "GET"])
    #expect(requests[0].url?.path == "/api/v1/transfers")
    let queries = requests.map { URLComponents(url: $0.url!, resolvingAgainstBaseURL: false)?.queryItems ?? [] }
    #expect(queries[0] == [URLQueryItem(name: "page", value: "1"), URLQueryItem(name: "per_page", value: "100")])
    #expect(queries[1].first?.value == "2")
  }

  @Test("No transfers is an empty list")
  func transfersEmpty() async throws {
    let json = #"{"transfers":[],"pagination":{"page":1,"per_page":100,"total_count":0,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    #expect(try await TransfersAPIClient(transport: transport(stub)).fetchTransfers().isEmpty)
  }

  @Test("An unknown status, a short page, a missing side and a refused read all fail")
  func transfersFailures() async throws {
    func page(_ transfer: String, total: Int = 1) -> String {
      #"{"transfers":[\#(transfer)],"pagination":{"page":1,"per_page":100,"total_count":\#(total),"total_pages":1}}"#
    }
    let stub = HTTPDataTransportStub([
      try .http(json: page(transferJSON(1, status: "mystery"))),
      try .http(json: page(transferJSON(1, status: "confirmed"), total: 3)),
      try .http(json: page(#"{"id":"00000000-0000-4000-8000-000000000901","status":"confirmed"}"#)),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403),
      try .http(json: #"{"error":"invalid_filter"}"#, status: 422)
    ])
    let client = TransfersAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchTransfers() }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchTransfers() }
    await #expect(throws: (any Error).self) { _ = try await client.fetchTransfers() }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchTransfers() }
    await #expect(throws: SureAPIError.validation) { _ = try await client.fetchTransfers() }
  }

  @Test("Rejected transfers are read with both sides")
  func rejectedTransfers() async throws {
    let json = """
    {"rejected_transfers":[{"id":"00000000-0000-4000-8000-000000000a01",
      "inflow_transaction":\(side(2, cents: -25000, account: "Savings")),
      "outflow_transaction":\(side(1, cents: 25000, account: "Checking")),
      "created_at":"2026-08-11T10:00:00Z","updated_at":"2026-08-11T10:00:00Z"}],
     "pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    let rejected = try await TransfersAPIClient(transport: transport(stub)).fetchRejectedTransfers()

    #expect(rejected.count == 1)
    #expect(rejected[0].outflow.accountName == "Checking")
    #expect(rejected[0].outflow.name == "Transfer")
    #expect(try rejected[0].inflow.date == LocalDate(year: 2026, month: 8, day: 12))
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/rejected_transfers")
  }

  @Test("No rejected transfers is an empty list; a malformed one and a missing scope fail")
  func rejectedTransfersEmptyAndFailures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"rejected_transfers":[],"pagination":{"page":1,"per_page":100,"total_count":0,"total_pages":1}}"#),
      try .http(json: #"{"rejected_transfers":[{"id":"00000000-0000-4000-8000-000000000a01"}],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#),
      try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)
    ])
    let client = TransfersAPIClient(transport: transport(stub))
    #expect(try await client.fetchRejectedTransfers().isEmpty)
    await #expect(throws: (any Error).self) { _ = try await client.fetchRejectedTransfers() }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchRejectedTransfers() }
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
