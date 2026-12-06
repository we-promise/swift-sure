import Foundation
import Testing
@testable import Sure

/// Contract: the Sure OpenAPI document (`/api/v1/valuations`, `/api/v1/balances`,
/// `/api/v1/syncs`), as noted under "Account values and sync status" in
/// `Docs/SureContractBaseline.md`. Fixtures are sanitized and inline.
@Suite("Valuations, balances and syncs API")
struct AccountValuesAPIClientTests {
  private let accountID = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  private let otherAccountID = UUID(uuidString: "00000000-0000-4000-8000-000000000102")!
  private let valuationID = UUID(uuidString: "00000000-0000-4000-8000-000000000601")!
  private let usd = CurrencyCode("USD")!

  // MARK: Valuations

  private func valuationJSON(
    id: String = "00000000-0000-4000-8000-000000000601", date: String = "2026-08-01",
    amount: String = "1250.5", notes: String = "null", account: UUID? = nil
  ) -> String {
    """
    {"id":"\(id)","date":"\(date)","amount":"\(amount)","currency":"USD","notes":\(notes),"kind":"reconciliation",
     "account":{"id":"\((account ?? accountID).uuidString.lowercased())","name":"House","account_type":"property"},
     "created_at":"2026-08-01T10:00:00Z","updated_at":"2026-08-01T10:00:00Z"}
    """
  }

  @Test("Recorded values are read for one account across every page, newest first")
  func valuations() async throws {
    func page(_ number: Int, _ body: String) -> String {
      #"{"valuations":[\#(body)],"pagination":{"page":\#(number),"per_page":1,"total_count":2,"total_pages":2}}"#
    }
    let stub = HTTPDataTransportStub([
      try .http(json: page(1, valuationJSON(date: "2026-07-01", notes: #""  Appraisal ""#))),
      try .http(json: page(2, valuationJSON(id: "00000000-0000-4000-8000-000000000602", date: "2026-08-01", amount: "$1,300.00")))
    ])
    let values = try await ValuationsAPIClient(transport: transport(stub)).fetchAll(accountID: accountID)

    #expect(values.map(\.date.iso8601String) == ["2026-08-01", "2026-07-01"])
    #expect(values[1].amount == Decimal(string: "1250.5"))
    #expect(values[1].notes == "Appraisal")
    #expect(values[1].currency == usd)
    #expect(values[1].accountID == accountID)
    // A formatted amount is kept as Sure wrote it and never parsed.
    #expect(values[0].amount == nil)
    #expect(values[0].amountText == "$1,300.00")
    #expect(values[0].notes == nil)

    let requests = await stub.requests()
    #expect(requests.count == 2)
    #expect(requests[0].httpMethod == "GET")
    #expect(requests[0].url?.path == "/api/v1/valuations")
    #expect(query(requests[0]) == ["account_id": accountID.uuidString.lowercased(), "page": "1", "per_page": "100"])
    #expect(query(requests[1])["page"] == "2")
  }

  @Test("No recorded values is an empty list")
  func valuationsEmpty() async throws {
    let json = #"{"valuations":[],"pagination":{"page":1,"per_page":100,"total_count":0,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    #expect(try await ValuationsAPIClient(transport: transport(stub)).fetchAll(accountID: accountID).isEmpty)
  }

  @Test("A value of another account is never shown under this one")
  func valuationOfAnotherAccount() async throws {
    let json = #"{"valuations":[\#(valuationJSON(account: otherAccountID))],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await ValuationsAPIClient(transport: transport(stub)).fetchAll(accountID: accountID)
    }
  }

  @Test("A valuation without its required fields is rejected")
  func valuationsMalformed() async throws {
    let json = #"{"valuations":[{"id":"00000000-0000-4000-8000-000000000601","date":"2026-08-01"}],"pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await ValuationsAPIClient(transport: transport(stub)).fetchAll(accountID: accountID)
    }
  }

  @Test("Recording a value posts the account, amount and date", arguments: [201, 200])
  func createValuation(status: Int) async throws {
    let stub = HTTPDataTransportStub([try .http(json: valuationJSON(), status: status)])
    let saved = try await ValuationsAPIClient(transport: transport(stub)).create(
      AccountValuationDraft(amount: Decimal(string: "1250.5")!, date: try LocalDate(year: 2026, month: 8, day: 1), notes: " "),
      accountID: accountID
    )

    #expect(saved.id == valuationID)
    #expect(saved.amount == Decimal(string: "1250.5"))
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.path == "/api/v1/valuations")
    let fields = try body(request)
    #expect(fields["account_id"] as? String == accountID.uuidString.lowercased())
    #expect((fields["amount"] as? NSNumber)?.decimalValue == Decimal(string: "1250.5"))
    #expect(fields["date"] as? String == "2026-08-01")
    // A blank note is left out; `upsert` is never sent.
    #expect(fields.keys.sorted() == ["account_id", "amount", "date"])
  }

  @Test("Correcting a value patches amount and date together and always sends the note")
  func updateValuation() async throws {
    let stub = HTTPDataTransportStub([try .http(json: valuationJSON(date: "2026-08-02", amount: "0"))])
    let saved = try await ValuationsAPIClient(transport: transport(stub)).update(
      id: valuationID,
      AccountValuationDraft(amount: 0, date: try LocalDate(year: 2026, month: 8, day: 2), notes: ""),
      accountID: accountID
    )

    #expect(saved.amount == 0)
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "PATCH")
    #expect(request.url?.path == "/api/v1/valuations/\(valuationID.uuidString.lowercased())")
    let fields = try body(request)
    #expect((fields["amount"] as? NSNumber)?.decimalValue == 0)
    #expect(fields["date"] as? String == "2026-08-02")
    #expect(fields["notes"] as? String == "")
    #expect(fields["account_id"] == nil)
  }

  @Test("Refused writes keep their reason apart")
  func valuationWriteErrors() async throws {
    let draft = AccountValuationDraft(amount: 1, date: try LocalDate(year: 2026, month: 8, day: 1), notes: "")
    let cases: [(Int, SureAPIError)] = [(401, .unauthorized), (403, .forbidden), (404, .notFound), (422, .validation)]
    for (status, expected) in cases {
      let stub = HTTPDataTransportStub([try .http(json: #"{"error":"refused"}"#, status: status)])
      await #expect(throws: expected) {
        _ = try await ValuationsAPIClient(transport: transport(stub)).update(id: valuationID, draft, accountID: accountID)
      }
    }
  }

  // MARK: Balances

  private func balanceJSON(_ number: Int, date: String, cents: Int64, currency: String = "USD", account: UUID? = nil) -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000070\(number)","date":"\(date)","currency":"\(currency)","flows_factor":1.0,
     "balance":"x","balance_cents":\(cents),"start_balance":"x","start_balance_cents":0,
     "end_balance":"x","end_balance_cents":\(cents),
     "account":{"id":"\((account ?? accountID).uuidString.lowercased())","name":"Checking","account_type":"depository"},
     "created_at":"2026-08-01T10:00:00Z","updated_at":"2026-08-01T10:00:00Z"}
    """
  }

  private func balanceRequest() throws -> AccountBalanceRequest {
    AccountBalanceRequest(
      accountID: accountID, currency: usd,
      startDate: try LocalDate(year: 2026, month: 8, day: 1), endDate: try LocalDate(year: 2026, month: 8, day: 3)
    )
  }

  private func balancePage(_ number: Int, of pages: Int, total: Int, _ records: [String]) -> String {
    #"{"balances":[\#(records.joined(separator: ","))],"pagination":{"page":\#(number),"per_page":2,"total_count":\#(total),"total_pages":\#(pages)}}"#
  }

  @Test("Balance history is read for one account, currency and window, every page, oldest first")
  func balances() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: balancePage(1, of: 2, total: 3, [
        balanceJSON(3, date: "2026-08-03", cents: 30_000), balanceJSON(1, date: "2026-08-01", cents: -1_050)
      ])),
      try .http(json: balancePage(2, of: 2, total: 3, [balanceJSON(2, date: "2026-08-02", cents: 0)]))
    ])
    let points = try await BalancesAPIClient(transport: transport(stub)).fetchAll(try balanceRequest())

    #expect(points.map(\.date.iso8601String) == ["2026-08-01", "2026-08-02", "2026-08-03"])
    #expect(points.map(\.balance.minorUnits) == [-1_050, 0, 30_000])
    #expect(points.allSatisfy { $0.balance.currency == usd })
    let requests = await stub.requests()
    #expect(requests.count == 2)
    #expect(requests[0].httpMethod == "GET")
    #expect(requests[0].url?.path == "/api/v1/balances")
    #expect(query(requests[0]) == [
      "account_id": accountID.uuidString.lowercased(), "currency": "USD",
      "start_date": "2026-08-01", "end_date": "2026-08-03", "page": "1", "per_page": "100"
    ])
    #expect(query(requests[1])["page"] == "2")
  }

  @Test("No balance history is an empty list")
  func balancesEmpty() async throws {
    let stub = HTTPDataTransportStub([try .http(json: balancePage(1, of: 1, total: 0, []))])
    #expect(try await BalancesAPIClient(transport: transport(stub)).fetchAll(try balanceRequest()).isEmpty)
  }

  @Test("A balance outside what was asked for is a wrong answer")
  func balancesOutsideRequest() async throws {
    let wrong = [
      balanceJSON(1, date: "2026-08-01", cents: 1, account: otherAccountID),
      balanceJSON(1, date: "2026-08-01", cents: 1, currency: "EUR"),
      balanceJSON(1, date: "2026-07-31", cents: 1)
    ]
    for record in wrong {
      let stub = HTTPDataTransportStub([try .http(json: balancePage(1, of: 1, total: 1, [record]))])
      await #expect(throws: SureAPIError.decoding) {
        _ = try await BalancesAPIClient(transport: transport(stub)).fetchAll(try balanceRequest())
      }
    }
  }

  @Test("A short page and a refused filter are reported")
  func balancesErrors() async throws {
    let short = HTTPDataTransportStub([try .http(json: balancePage(1, of: 1, total: 2, [balanceJSON(1, date: "2026-08-01", cents: 1)]))])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await BalancesAPIClient(transport: transport(short)).fetchAll(try balanceRequest())
    }
    let malformed = HTTPDataTransportStub([try .http(json: #"{"balances":[{"id":"x"}],"pagination":{"page":1,"per_page":2,"total_count":1,"total_pages":1}}"#)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await BalancesAPIClient(transport: transport(malformed)).fetchAll(try balanceRequest())
    }
    let refused = HTTPDataTransportStub([try .http(json: #"{"error":"invalid filter"}"#, status: 422)])
    await #expect(throws: SureAPIError.validation) {
      _ = try await BalancesAPIClient(transport: transport(refused)).fetchAll(try balanceRequest())
    }
    let forbidden = HTTPDataTransportStub([try .http(json: #"{"error":"insufficient_scope"}"#, status: 403)])
    await #expect(throws: SureAPIError.forbidden) {
      _ = try await BalancesAPIClient(transport: transport(forbidden)).fetchAll(try balanceRequest())
    }
  }

  // MARK: Syncs

  private func syncJSON(
    _ number: Int, status: String, created: String, name: String = #""First Harbor""#,
    parent: String = "null", extra: String = ""
  ) -> String {
    """
    {"id":"00000000-0000-4000-8000-00000000080\(number)","status":"\(status)","in_progress":false,"terminal":true,
     "syncable":{"type":"PlaidItem","id":"00000000-0000-4000-8000-000000000901","name":\(name)},
     "parent_id":\(parent),"children_count":0,"window_start_date":null,"window_end_date":null,
     "pending_at":"\(created)","created_at":"\(created)","updated_at":"\(created)"\(extra)}
    """
  }

  @Test("Recent syncs come from the first page at the largest size, newest first")
  func recentSyncs() async throws {
    let json = """
    {"data":[
      \(syncJSON(1, status: "completed", created: "2026-08-14T08:00:00Z",
                 extra: #","syncing_at":"2026-08-14T08:00:05Z","completed_at":"2026-08-14T08:01:00Z","error":null"#)),
      \(syncJSON(2, status: "failed", created: "2026-08-15T08:00:00Z", name: "null",
                 parent: #""00000000-0000-4000-8000-000000000801""#,
                 extra: #","failed_at":"2026-08-15T08:02:00Z","error":{"message":" Bank refused "}"#))],
     "meta":{"page":1,"per_page":100,"total_count":240,"total_pages":3}}
    """
    let stub = HTTPDataTransportStub([try .http(json: json)])
    let page = try await SyncsAPIClient(transport: transport(stub)).fetchRecent()

    #expect(page.totalCount == 240)
    #expect(page.syncs.map(\.status) == [.failed, .completed])
    #expect(page.syncs[0].subjectName == nil)
    #expect(page.syncs[0].isPart)
    #expect(page.syncs[0].errorMessage == "Bank refused")
    #expect(page.syncs[0].finishedAt == ISO8601DateFormatter().date(from: "2026-08-15T08:02:00Z"))
    #expect(page.syncs[1].subjectName == "First Harbor")
    #expect(!page.syncs[1].isPart)
    #expect(page.syncs[1].startedAt == ISO8601DateFormatter().date(from: "2026-08-14T08:00:05Z"))
    #expect(page.syncs[1].finishedAt == ISO8601DateFormatter().date(from: "2026-08-14T08:01:00Z"))
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/syncs")
    #expect(query(request) == ["page": "1", "per_page": "100"])
    #expect(await stub.requests().count == 1)
  }

  @Test("No sync history is an empty page")
  func recentSyncsEmpty() async throws {
    let stub = HTTPDataTransportStub([try .http(json: #"{"data":[],"meta":{"page":1,"per_page":100,"total_count":0,"total_pages":1}}"#)])
    let page = try await SyncsAPIClient(transport: transport(stub)).fetchRecent()
    #expect(page == SyncHistoryPage(syncs: [], totalCount: 0))
  }

  @Test("An unknown sync status is not guessed at")
  func syncUnknownStatus() async throws {
    let json = #"{"data":[\#(syncJSON(1, status: "mystery", created: "2026-08-14T08:00:00Z"))],"meta":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await SyncsAPIClient(transport: transport(stub)).fetchRecent()
    }
  }

  @Test("Sync history that is malformed or refused is reported")
  func syncErrors() async throws {
    let malformed = HTTPDataTransportStub([try .http(json: #"{"data":[{"id":"x"}],"meta":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}"#)])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await SyncsAPIClient(transport: transport(malformed)).fetchRecent()
    }
    let forbidden = HTTPDataTransportStub([try .http(json: #"{"error":"forbidden"}"#, status: 403)])
    await #expect(throws: SureAPIError.forbidden) {
      _ = try await SyncsAPIClient(transport: transport(forbidden)).fetchRecent()
    }
  }

  @Test("The latest sync is read, and none is nil")
  func latestSync() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: #"{"data":\#(syncJSON(1, status: "syncing", created: "2026-08-14T08:00:00Z"))}"#),
      try .http(json: #"{"data":null}"#),
      try .http(json: #"{"data":{"id":"x"}}"#),
      try .http(json: #"{"error":"unauthorized"}"#, status: 401)
    ])
    let client = SyncsAPIClient(transport: transport(stub))

    let latest = try #require(try await client.fetchLatest())
    #expect(latest.status == .syncing)
    #expect(latest.subjectName == "First Harbor")
    #expect(try await client.fetchLatest() == nil)
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchLatest() }
    await #expect(throws: SureAPIError.unauthorized) { _ = try await client.fetchLatest() }
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/syncs/latest")
  }

  // MARK: Support

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }

  private func query(_ request: URLRequest) -> [String: String] {
    let items = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems ?? []
    return Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
  }

  private func body(_ request: URLRequest) throws -> [String: Any] {
    let object = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
    return try #require(object?["valuation"] as? [String: Any])
  }
}
