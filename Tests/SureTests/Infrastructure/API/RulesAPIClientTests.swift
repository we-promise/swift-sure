import Foundation
import Testing
@testable import Sure

/// Contract: `GET /api/v1/rules`, `/api/v1/rules/{id}` and `/api/v1/rule_runs`
/// in the Sure OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Rules API")
struct RulesAPIClientTests {
  private func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  private func ruleJSON(_ number: Int, name: String?, active: Bool = true) -> String {
    """
    {"id":"\(id(number).uuidString.lowercased())","name":\(name.map { "\"\($0)\"" } ?? "null"),
     "resource_type":"transaction","active":\(active),"effective_date":"2026-01-01",
     "conditions":[
       {"id":"\(id(number * 10 + 1).uuidString.lowercased())","condition_type":"compound","operator":"or","value":null,
        "sub_conditions":[
          {"id":"\(id(number * 10 + 2).uuidString.lowercased())","condition_type":"transaction_name","operator":"like",
           "value":"Uber","sub_conditions":[],"created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"}],
        "created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"}],
     "actions":[
       {"id":"\(id(number * 10 + 3).uuidString.lowercased())","action_type":"set_transaction_category",
        "value":"\(id(900).uuidString.lowercased())","created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"},
       {"id":"\(id(number * 10 + 4).uuidString.lowercased())","action_type":"a_new_kind_of_action",
        "value":null,"created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"}],
     "created_at":"2026-01-01T10:00:00Z","updated_at":"2026-01-01T10:00:00Z"}
    """
  }

  private func rulesPage(_ page: Int, of pages: Int, count: Int, perPage: Int = 1, _ rules: [String]) -> String {
    """
    {"data":[\(rules.joined(separator: ","))],
     "meta":{"current_page":\(page),"next_page":null,"prev_page":null,"total_pages":\(pages),
             "total_count":\(count),"per_page":\(perPage)}}
    """
  }

  private func runJSON(_ number: Int, rule: Int, status: String = "success", type: String = "scheduled") -> String {
    """
    {"id":"\(id(number).uuidString.lowercased())","rule_id":"\(id(rule).uuidString.lowercased())","rule_name":"Rides",
     "execution_type":"\(type)","status":"\(status)","transactions_queued":40,"transactions_processed":40,
     "transactions_modified":3,"pending_jobs_count":0,"executed_at":"2026-08-15T10:00:00Z","error_message":null,
     "rule":{"id":"\(id(rule).uuidString.lowercased())","name":"Rides","resource_type":"transaction","active":true},
     "created_at":"2026-08-15T10:00:00Z","updated_at":"2026-08-15T10:00:05Z"}
    """
  }

  @Test("Rules are read across every page, with nested conditions and unknown kinds kept")
  func rules() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: rulesPage(1, of: 2, count: 2, [ruleJSON(1, name: "Rides")])),
      try .http(json: rulesPage(2, of: 2, count: 2, [ruleJSON(2, name: nil, active: false)]))
    ])
    let rules = try await RulesAPIClient(transport: transport(stub)).fetchAll()

    #expect(rules.map(\.id) == [id(1), id(2)])
    #expect(rules.map(\.name) == ["Rides", nil])
    #expect(rules.map(\.isActive) == [true, false])
    #expect(rules[0].effectiveDate?.iso8601String == "2026-01-01")
    let group = try #require(rules[0].conditions.first)
    #expect(group.kind == "compound")
    #expect(group.comparison == "or")
    #expect(group.subConditions.map(\.kind) == ["transaction_name"])
    #expect(group.subConditions.first?.comparison == "like")
    #expect(group.subConditions.first?.value == "Uber")
    #expect(rules[0].actions.map(\.kind) == ["set_transaction_category", "a_new_kind_of_action"])
    #expect(rules[0].actions.first?.value == id(900).uuidString.lowercased())

    let requests = await stub.requests()
    #expect(requests.map { $0.url?.path } == ["/api/v1/rules", "/api/v1/rules"])
    #expect(requests.allSatisfy { $0.httpMethod == "GET" })
    #expect(query("page", requests[0]) == "1")
    #expect(query("page", requests[1]) == "2")
    #expect(query("per_page", requests[1]) == "100")
  }

  @Test("No rules is an empty list, whether Sure counts that as no pages or one", arguments: [0, 1])
  func noRules(pages: Int) async throws {
    let stub = HTTPDataTransportStub([try .http(json: rulesPage(1, of: pages, count: 0, perPage: 100, []))])
    #expect(try await RulesAPIClient(transport: transport(stub)).fetchAll().isEmpty)
    #expect(await stub.requests().count == 1)
  }

  @Test("A page that contradicts its own count is rejected")
  func shortPage() async throws {
    let stub = HTTPDataTransportStub([try .http(json: rulesPage(1, of: 1, count: 3, perPage: 100, []))])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await RulesAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("A rule missing a required field fails instead of being dropped")
  func malformedRule() async throws {
    let json = rulesPage(1, of: 1, count: 1, perPage: 100, [
      #"{"id":"00000000-0000-4000-8000-000000000001","resource_type":"transaction","active":true,"conditions":[]}"#
    ])
    let stub = HTTPDataTransportStub([try .http(json: json)])
    await #expect(throws: (any Error).self) {
      _ = try await RulesAPIClient(transport: transport(stub)).fetchAll()
    }
  }

  @Test("A key without read scope is an authorization failure, not bad credentials")
  func insufficientScope() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "error-insufficient-scope", status: 403)])
    do {
      _ = try await RulesAPIClient(transport: transport(stub)).fetchAll()
      Issue.record("Expected a failure")
    } catch {
      #expect(DataFailure(error) == .authorization)
    }
  }

  @Test("One rule is read by its ID, and a different rule in the answer is refused")
  func oneRule() async throws {
    let asked = ruleJSON(1, name: "Rides")
    let other = ruleJSON(2, name: "Other")
    let stub = HTTPDataTransportStub([
      try .http(json: "{\"data\":\(asked)}"),
      try .http(json: "{\"data\":\(other)}"),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    let client = RulesAPIClient(transport: transport(stub))
    #expect(try await client.fetch(id: id(1)).name == "Rides")
    let request = try #require(await stub.requests().first)
    #expect(request.httpMethod == "GET")
    #expect(request.url?.path == "/api/v1/rules/\(id(1).uuidString.lowercased())")
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetch(id: id(1)) }
    await #expect(throws: SureAPIError.notFound) { _ = try await client.fetch(id: id(1)) }
  }

  @Test("A rule's runs are read across every page with the rule filter")
  func runs() async throws {
    func page(_ number: Int, _ run: String) -> String {
      """
      {"data":[\(run)],"meta":{"current_page":\(number),"next_page":null,"prev_page":null,"total_pages":2,
       "total_count":2,"per_page":1}}
      """
    }
    let stub = HTTPDataTransportStub([
      try .http(json: page(1, runJSON(101, rule: 1, type: "manual"))),
      try .http(json: page(2, runJSON(102, rule: 1, status: "paused_for_review", type: "nightly")))
    ])
    let runs = try await RulesAPIClient(transport: transport(stub)).fetchRuns(ruleID: id(1))

    #expect(runs.map(\.id) == [id(101), id(102)])
    #expect(runs[0].ruleID == id(1))
    #expect(runs[0].ruleName == "Rides")
    #expect(runs[0].trigger == .manual)
    #expect(runs[0].outcome == .success)
    #expect(runs[0].transactionsQueued == 40)
    #expect(runs[0].transactionsProcessed == 40)
    #expect(runs[0].transactionsModified == 3)
    #expect(runs[0].executedAt == Date(timeIntervalSince1970: 1_786_788_000))
    #expect(runs[0].errorMessage == nil)
    // A status or trigger from a newer server is kept as written.
    #expect(runs[1].outcome == .other("paused_for_review"))
    #expect(runs[1].trigger == .other("nightly"))

    let requests = await stub.requests()
    #expect(requests.map { $0.url?.path } == ["/api/v1/rule_runs", "/api/v1/rule_runs"])
    #expect(requests.allSatisfy { $0.httpMethod == "GET" })
    #expect(query("rule_id", requests[0]) == id(1).uuidString.lowercased())
    #expect(query("page", requests[1]) == "2")
    #expect(query("per_page", requests[0]) == "100")
  }

  @Test("Every rule's runs are read without a filter; none is an empty list")
  func allRuns() async throws {
    let json = #"{"data":[],"meta":{"current_page":1,"total_pages":0,"total_count":0,"per_page":100}}"#
    let stub = HTTPDataTransportStub([try .http(json: json)])
    #expect(try await RulesAPIClient(transport: transport(stub)).fetchRuns().isEmpty)
    #expect(query("rule_id", try #require(await stub.requests().first)) == nil)
  }

  @Test("A run for another rule, a negative count or a missing field fails the read")
  func malformedRuns() async throws {
    func page(_ run: String) -> String {
      #"{"data":[\#(run)],"meta":{"current_page":1,"total_pages":1,"total_count":1,"per_page":100}}"#
    }
    let negative = runJSON(101, rule: 1).replacingOccurrences(of: #""transactions_modified":3"#, with: #""transactions_modified":-1"#)
    let stub = HTTPDataTransportStub([
      try .http(json: page(runJSON(101, rule: 2))),
      try .http(json: page(negative)),
      try .http(json: page(#"{"id":"00000000-0000-4000-8000-000000000101"}"#)),
      try .http(fixture: "error-insufficient-scope", status: 403)
    ])
    let client = RulesAPIClient(transport: transport(stub))
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchRuns(ruleID: id(1)) }
    await #expect(throws: SureAPIError.decoding) { _ = try await client.fetchRuns(ruleID: id(1)) }
    await #expect(throws: (any Error).self) { _ = try await client.fetchRuns(ruleID: id(1)) }
    await #expect(throws: SureAPIError.forbidden) { _ = try await client.fetchRuns(ruleID: id(1)) }
  }

  @Test("Names come from categories, merchants and tags")
  func names() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: """
      {"categories":[{"id":"\(id(900).uuidString.lowercased())","name":"Transport","color":"#fff","icon":"x",
        "subcategories_count":0,"created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}],
       "pagination":{"page":1,"per_page":100,"total_count":1,"total_pages":1}}
      """),
      try .http(json: """
      [{"id":"\(id(901).uuidString.lowercased())","name":"Uber","type":"FamilyMerchant",
        "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}]
      """),
      try .http(json: """
      [{"id":"\(id(902).uuidString.lowercased())","name":"Work","color":"#fff",
        "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}]
      """)
    ])
    let names = try await RuleNamesAPIClient(transport: transport(stub)).fetchAll()

    #expect(names == [id(900): "Transport", id(901): "Uber", id(902): "Work"])
    let requests = await stub.requests()
    #expect(requests.map { $0.url?.path } == ["/api/v1/categories", "/api/v1/merchants", "/api/v1/tags"])
    #expect(requests.allSatisfy { $0.httpMethod == "GET" })
  }

  @Test("A list of names that cannot be read is left out; the others still come")
  func namesDegrade() async throws {
    let stub = HTTPDataTransportStub([
      try .http(fixture: "error-insufficient-scope", status: 403),
      try .http(json: #"[{"id":"oops"}]"#),
      try .http(json: """
      [{"id":"\(id(902).uuidString.lowercased())","name":"Work","color":"#fff",
        "created_at":"2026-08-27T10:00:00Z","updated_at":"2026-08-27T10:00:00Z"}]
      """)
    ])
    #expect(try await RuleNamesAPIClient(transport: transport(stub)).fetchAll() == [id(902): "Work"])
  }

  private func transport(_ stub: HTTPDataTransportStub) -> SureAPITransport {
    SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    )
  }

  private func query(_ name: String, _ request: URLRequest) -> String? {
    guard let url = request.url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    return components.queryItems?.first { $0.name == name }?.value
  }
}
