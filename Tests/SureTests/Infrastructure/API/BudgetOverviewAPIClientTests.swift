import Foundation
import Testing
@testable import Sure

/// Contract: `GET /api/v1/budgets` and `/api/v1/budgets/{id}` in the Sure
/// OpenAPI at the revision pinned in `Docs/SureContractBaseline.md`.
@Suite("Budget overview API")
struct BudgetOverviewAPIClientTests {
  private let budgetID = UUID(uuidString: "00000000-0000-4000-8000-000000000602")!

  private func detailJSON(id: String = "00000000-0000-4000-8000-000000000602", currency: String = "USD",
                          figures: String) -> String {
    """
    {"id":"\(id)","start_date":"2026-08-01","end_date":"2026-08-31","name":"August 2026","currency":"\(currency)",
     "initialized":true,"current":true,\(figures)
     "created_at":"2026-07-20T10:00:00Z","updated_at":"2026-08-28T18:00:00Z"}
    """
  }

  private let allFigures = """
    "budgeted_spending":"$1,200.00","budgeted_spending_cents":120000,
    "expected_income":"$2,400.00","expected_income_cents":240000,
    "allocated_spending":"$1,300.00","allocated_spending_cents":130000,
    "actual_spending":"$812.45","actual_spending_cents":81245,
    "actual_income":"$2,150.00","actual_income_cents":215000,
    "available_to_spend":"$387.55","available_to_spend_cents":38755,
    "available_to_allocate":"-$100.00","available_to_allocate_cents":-10000,
    """

  @Test("Finds the current budget across pages, then reads its whole-month figures with their signs")
  func overview() async throws {
    let stub = HTTPDataTransportStub([
      try .http(fixture: "budgets-page-1"),
      try .http(fixture: "budgets-page-2"),
      try .http(fixture: "budget-categories-empty"),
      try .http(json: detailJSON(figures: allFigures))
    ])
    let overview = try #require(try await client(stub).fetchCurrentBudget().overview)
    let usd = try #require(CurrencyCode("USD"))

    #expect(overview.budgetID == budgetID)
    #expect(overview.availableToSpend == Money(minorUnits: 38_755, currency: usd))
    #expect(overview.expectedIncome == Money(minorUnits: 240_000, currency: usd))
    #expect(overview.actualIncome == Money(minorUnits: 215_000, currency: usd))
    #expect(overview.budgetedSpending == Money(minorUnits: 120_000, currency: usd))
    #expect(overview.actualSpending == Money(minorUnits: 81_245, currency: usd))
    #expect(overview.availableToAllocate == Money(minorUnits: -10_000, currency: usd))

    let requests = await stub.requests()
    #expect(requests.map { $0.url?.path } == [
      "/api/v1/budgets", "/api/v1/budgets", "/api/v1/budget_categories", "/api/v1/budgets/\(budgetID.uuidString.lowercased())"
    ])
    #expect(requests.allSatisfy { $0.httpMethod == "GET" })
    #expect(requests[3].url?.query == nil)
  }

  @Test("Figures Sure leaves out stay unknown instead of becoming zero")
  func missingFigures() async throws {
    let stub = HTTPDataTransportStub([
      try .http(fixture: "budgets-page-1"),
      try .http(fixture: "budgets-page-2"),
      try .http(fixture: "budget-categories-empty"),
      try .http(json: detailJSON(figures: #""expected_income":null,"expected_income_cents":null,"#))
    ])
    let overview = try #require(try await client(stub).fetchCurrentBudget().overview)
    #expect(overview.isEmpty)
  }

  @Test("No budgets, or none that is current, is no overview and no detail request",
        arguments: ["budgets-empty", "budgets-no-current"])
  func noCurrentBudget(fixture: String) async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: fixture)])
    #expect(try await client(stub).fetchCurrentBudget().overview == nil)
    #expect(await stub.requests().count == 1)
  }

  @Test("A detail for another budget, in another currency or without its ID is refused")
  func mismatched() async throws {
    for json in [
      detailJSON(id: "00000000-0000-4000-8000-000000000699", figures: allFigures),
      detailJSON(currency: "EUR", figures: allFigures),
      detailJSON(figures: allFigures).replacingOccurrences(of: "2026-08-01", with: "2026-07-21"),
      detailJSON(figures: allFigures).replacingOccurrences(of: "2026-08-31", with: "2026-09-20"),
      detailJSON(figures: allFigures).replacingOccurrences(of: "true", with: "false"),
      detailJSON(figures: allFigures).replacingOccurrences(of: "38755", with: "-9223372036854775808"),
      #"{"currency":"USD"}"#
    ] {
      let stub = HTTPDataTransportStub([
        try .http(fixture: "budgets-page-1"),
        try .http(fixture: "budgets-page-2"),
        try .http(fixture: "budget-categories-empty"),
        try .http(json: json)
      ])
      await #expect(throws: (any Error).self) { _ = try await client(stub).fetchCurrentBudget().overview }
    }
  }

  @Test("Two current budgets, a budget that has gone and a key without scope each fail as themselves")
  func failures() async throws {
    let twoCurrent = HTTPDataTransportStub([try .http(fixture: "budgets-multiple-current")])
    await #expect(throws: SureAPIError.decoding) { _ = try await client(twoCurrent).fetchCurrentBudget().overview }

    let gone = HTTPDataTransportStub([
      try .http(fixture: "budgets-page-1"),
      try .http(fixture: "budgets-page-2"),
      try .http(fixture: "budget-categories-empty"),
      try .http(json: #"{"error":"not_found"}"#, status: 404)
    ])
    await #expect(throws: SureAPIError.notFound) { _ = try await client(gone).fetchCurrentBudget().overview }

    let readOnly = HTTPDataTransportStub([try .http(fixture: "error-insufficient-scope", status: 403)])
    await #expect(throws: SureAPIError.forbidden) { _ = try await client(readOnly).fetchCurrentBudget().overview }
  }

  private func client(_ stub: HTTPDataTransportStub) -> BudgetsAPIClient {
    BudgetsAPIClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!, dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    ))
  }
}
