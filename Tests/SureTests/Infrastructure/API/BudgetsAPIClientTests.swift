import Foundation
import Testing
@testable import Sure

@Suite("Budgets API client")
struct BudgetsAPIClientTests {
  @Test("Paginates budgets and categories, then hydrates every category detail")
  func paginationSelectionAndDetailHydration() async throws {
    let stub = HTTPDataTransportStub([
      try .http(fixture: "budgets-page-1"),
      try .http(fixture: "budgets-page-2"),
      try .http(fixture: "budget-categories-page-1"),
      try .http(fixture: "budget-categories-page-2"),
      try .http(fixture: "budget-category-groceries-detail"),
      try .http(fixture: "budget-category-housing-detail"),
      try .http(fixture: "budget-current-detail")
    ])

    let records = try await makeClient(stub).fetchCurrentBudget().categories

    #expect(records.map(\.id.uuidString) == [
      "00000000-0000-4000-8000-000000000611",
      "00000000-0000-4000-8000-000000000612"
    ])
    #expect(records.map(\.name) == ["Groceries", "Housing"])
    let usd = try #require(CurrencyCode("USD"))
    #expect(records[0].spent == Money(
      minorUnits: 12_345,
      currency: usd
    ))
    #expect(records[1].limit.minorUnits == 70_000)
    #expect(records.allSatisfy { $0.spent.currency == $0.limit.currency })

    let requests = await stub.requests()
    #expect(requests.count == 7)
    #expect(requests.map { $0.url?.path } == [
      "/api/v1/budgets",
      "/api/v1/budgets",
      "/api/v1/budget_categories",
      "/api/v1/budget_categories",
      "/api/v1/budget_categories/00000000-0000-4000-8000-000000000611",
      "/api/v1/budget_categories/00000000-0000-4000-8000-000000000612",
      "/api/v1/budgets/00000000-0000-4000-8000-000000000602"
    ])
    #expect(queryValue("page", in: requests[0]) == "1")
    #expect(queryValue("page", in: requests[1]) == "2")
    #expect(queryValue("per_page", in: requests[0]) == "100")
    #expect(queryValue("budget_id", in: requests[2]) ==
      "00000000-0000-4000-8000-000000000602")
    #expect(queryValue("page", in: requests[2]) == "1")
    #expect(queryValue("page", in: requests[3]) == "2")
    #expect(queryValue("per_page", in: requests[3]) == "100")
    #expect(requests[4].url?.query == nil)
    #expect(requests.allSatisfy { $0.httpMethod == "GET" })
  }

  @Test("An empty budget collection is a successful empty result")
  func emptyBudgets() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "budgets-empty")])
    let records = try await makeClient(stub).fetchCurrentBudget().categories
    #expect(records.isEmpty)
    #expect(await stub.requests().count == 1)
  }

  @Test("A family with no current budget does not load categories")
  func noCurrentBudget() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "budgets-no-current")])
    let records = try await makeClient(stub).fetchCurrentBudget().categories
    #expect(records.isEmpty)
    #expect(await stub.requests().count == 1)
  }

  @Test("A current budget with no categories is a successful empty result")
  func emptyCategories() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON),
      try .http(fixture: "budget-categories-empty"),
      try .http(fixture: "budget-current-detail")
    ])
    let records = try await makeClient(stub).fetchCurrentBudget().categories
    #expect(records.isEmpty)
    #expect(await stub.requests().count == 3)
  }

  @Test("Multiple current budgets fail instead of selecting arbitrarily")
  func multipleCurrentBudgets() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "budgets-multiple-current")])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await makeClient(stub).fetchCurrentBudget().categories
    }
    #expect(await stub.requests().count == 1)
  }

  @Test("A budget missing its required currency fails the collection")
  func malformedBudget() async throws {
    let stub = HTTPDataTransportStub([try .http(fixture: "budgets-malformed")])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await makeClient(stub).fetchCurrentBudget().categories
    }
  }

  @Test("A category detail without exact minor units fails the collection")
  func malformedCategoryDetail() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON),
      try .http(json: singleCategoryCollectionJSON),
      try .http(fixture: "budget-category-malformed-detail")
    ])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await makeClient(stub).fetchCurrentBudget().categories
    }
  }

  @Test("A category summary without its server ID fails instead of inventing one")
  func malformedCategorySummary() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON),
      try .http(fixture: "budget-categories-malformed")
    ])
    await #expect(throws: SureAPIError.decoding) {
      _ = try await makeClient(stub).fetchCurrentBudget().categories
    }
  }

  @Test("Category collection authorization failures remain distinct")
  func categoryAuthorizationFailure() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON),
      try .http(fixture: "error-insufficient-scope", status: 403)
    ])
    await #expect(throws: SureAPIError.forbidden) {
      _ = try await makeClient(stub).fetchCurrentBudget().categories
    }
  }

  /// Pinned Budget and BudgetCategory shapes, including the separate display limit.
  enum Allocation: CaseIterable {
    case inherited, fundedChild, parentReserve, uncategorized, rollover, overspent
  }

  @Test("Only the selected detail sets the headline", arguments: Allocation.allCases)
  func hierarchy(_ allocation: Allocation) async throws {
    let inherited = allocation == .inherited
    let own = inherited ? 0 : (allocation == .parentReserve ? 30_000 : 50_000)
    let rollover = allocation == .rollover ? 5_000 : 0
    let spent = allocation == .uncategorized ? 14_000 : (allocation == .overspent ? 53_000 : 10_000)
    let parent = categoryJSON(child: false, inherits: false, own: 50_000, rollover: 0)
    let child = categoryJSON(child: true, inherits: inherited, own: own, rollover: rollover)
    let summaries = """
    {"budget_categories":[\(parent),\(child)],"pagination":{"page":1,"per_page":100,"total_count":2,"total_pages":1}}
    """.replacingOccurrences(of: #""actual_spending":"$100.00","actual_spending_cents":10000,"#, with: "")
    let detail = """
    {"id":"00000000-0000-4000-8000-000000000602","start_date":"2026-08-01","end_date":"2026-08-31",
     "current":true,"name":"August","initialized":true,"currency":"USD","owner":null,
     "budgeted_spending_cents":50000,"actual_spending_cents":\(spent),"available_to_spend_cents":\(50_000 - spent),
     "created_at":"2026-07-20T10:00:00Z","updated_at":"2026-08-28T18:00:00Z"}
    """
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON.replacingOccurrences(of: "120000", with: "50000")
        .replacingOccurrences(of: "$1,200.00", with: "$500.00")),
      try .http(json: summaries),
      try .http(json: parent), try .http(json: child), try .http(json: detail)
    ])
    let snapshot = try await makeClient(stub).fetchCurrentBudget()
    #expect(snapshot.categories.map(\.name) == ["Food", "Groceries"])
    let grocery = try #require(snapshot.categories.last)
    #expect(grocery.inheritsParentBudget == inherited)
    #expect(grocery.limit.minorUnits == (inherited ? 50_000 : Int64(own)))
    let figures = try #require(snapshot.overview)
    let totals = try #require(BudgetTotals(figures))
    #expect(totals.limit.minorUnits == 50_000)
    #expect(totals.spent.minorUnits == Int64(spent))
    #expect(totals.remaining.minorUnits == Int64(50_000 - spent))
    #expect(await stub.requests().count == 5)
  }

  @Test("A changed inheritance flag during hydration rejects the entire read")
  func changedAllocation() async throws {
    let stub = HTTPDataTransportStub([
      try .http(json: currentBudgetCollectionJSON), try .http(json: singleCategoryCollectionJSON),
      try .http(json: categoryJSON(child: false, inherits: true, own: 0, rollover: 0))
    ])
    await #expect(throws: SureAPIError.decoding) { _ = try await makeClient(stub).fetchCurrentBudget() }
    #expect(await stub.requests().count == 3)
  }

  private func categoryJSON(child: Bool, inherits: Bool, own: Int, rollover: Int) -> String {
    let number = child ? 2 : 1
    let parent = child ? #""00000000-0000-4000-8000-000000000621""# : "null"
    let limit = inherits ? 50_000 : own
    return """
    {"id":"00000000-0000-4000-8000-00000000061\(number)","budget_id":"00000000-0000-4000-8000-000000000602",
     "currency":"USD","subcategory":\(child),"inherits_parent_budget":\(inherits),"rollover_enabled":\(rollover != 0),
     "budgeted_spending_cents":\(own),"rolled_over_amount_cents":\(rollover),
     "display_budgeted_spending":"$\(limit / 100).00","display_budgeted_spending_cents":\(limit),
     "actual_spending":"$100.00","actual_spending_cents":10000,
     "category":{"id":"00000000-0000-4000-8000-00000000062\(number)",
                 "name":"\(child ? "Groceries" : "Food")","parent_id":\(parent)},
     "created_at":"2026-07-20T10:00:00Z","updated_at":"2026-08-28T18:00:00Z"}
    """
  }

  private func makeClient(_ stub: HTTPDataTransportStub) -> BudgetsAPIClient {
    BudgetsAPIClient(transport: SureAPITransport(
      baseURL: URL(string: "https://sure.example")!,
      dataTransport: stub,
      authorizer: UnauthenticatedRequestAuthorizer()
    ))
  }

  private func queryValue(_ name: String, in request: URLRequest) -> String? {
    guard let url = request.url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
      return nil
    }
    return components.queryItems?.first { $0.name == name }?.value
  }

  private var currentBudgetCollectionJSON: String {
    """
    {
      "budgets": [{
        "id": "00000000-0000-4000-8000-000000000602",
        "start_date": "2026-08-01",
        "end_date": "2026-08-31",
        "name": "August 2026",
        "currency": "USD",
        "initialized": true,
        "current": true,
        "allocated_spending": "$1,200.00",
        "allocated_spending_cents": 120000,
        "created_at": "2026-07-20T10:00:00Z",
        "updated_at": "2026-08-28T18:00:00Z"
      }],
      "pagination": {
        "page": 1, "per_page": 100, "total_count": 1, "total_pages": 1
      }
    }
    """
  }

  private var singleCategoryCollectionJSON: String {
    """
    {
      "budget_categories": [{
        "id": "00000000-0000-4000-8000-000000000611",
        "budget_id": "00000000-0000-4000-8000-000000000602",
        "currency": "USD",
        "inherits_parent_budget": false,
        "category": {
          "id": "00000000-0000-4000-8000-000000000621",
          "name": "Groceries"
        }
      }],
      "pagination": {
        "page": 1, "per_page": 100, "total_count": 1, "total_pages": 1
      }
    }
    """
  }
}
