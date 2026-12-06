import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Budget overview store")
struct BudgetOverviewStoreTests {
  private static let usd = CurrencyCode("USD")!
  private static let budgetID = UUID(uuidString: "00000000-0000-4000-8000-000000000602")!

  private static func overview(spentCents: Int64 = 81_245, leftCents: Int64? = 10_000) -> BudgetOverview {
    BudgetOverview(
      budgetID: budgetID,
      expectedIncome: Money(minorUnits: 240_000, currency: usd),
      actualIncome: Money(minorUnits: 215_000, currency: usd),
      budgetedSpending: Money(minorUnits: 120_000, currency: usd),
      actualSpending: Money(minorUnits: spentCents, currency: usd),
      availableToAllocate: leftCents.map { Money(minorUnits: $0, currency: usd) }
    )
  }

  @Test("Loading shows Sure's figures; a later load replaces them")
  func load() async {
    let client = BudgetOverviewClientFake(results: [.success(Self.overview()), .success(Self.overview(spentCents: 90_000))])
    let store = BudgetOverviewStore(client: client)
    #expect(store.overview == nil)

    await store.load()
    #expect(store.overview == Self.overview())
    await store.load()
    #expect(store.overview?.actualSpending?.minorUnits == 90_000)
  }

  @Test("No current budget is no overview")
  func noBudget() async {
    let store = BudgetOverviewStore(client: BudgetOverviewClientFake(results: [.success(nil)]))
    await store.load()
    #expect(store.overview == nil)
  }

  @Test("A first load that fails shows nothing instead of an error")
  func firstLoadFails() async {
    let store = BudgetOverviewStore(client: BudgetOverviewClientFake(results: [.failure(SureAPIError.forbidden)]))
    await store.load()
    #expect(store.overview == nil)
  }

  @Test("Figures stay while Sure cannot be reached or a read is cancelled, and go on any other failure")
  func laterFailures() async {
    let client = BudgetOverviewClientFake(results: [
      .success(Self.overview()), .failure(URLError(.notConnectedToInternet)), .failure(CancellationError()),
      .failure(SureAPIError.decoding)
    ])
    let store = BudgetOverviewStore(client: client)
    await store.load()
    await store.load()
    #expect(store.overview == Self.overview())
    await store.load()
    #expect(store.overview == Self.overview())
    await store.load()
    #expect(store.overview == nil)
  }

  @Test("Resetting for a new session forgets the figures and drops an answer still on its way")
  func reset() async {
    let client = BudgetOverviewClientFake(results: [.success(Self.overview()), .success(Self.overview())])
    let store = BudgetOverviewStore(client: client)
    await store.load()
    store.reset()
    #expect(store.overview == nil)

    client.beforeAnswer = { store.reset() }
    await store.load()
    #expect(store.overview == nil)
  }

  @Test("The card has one line for each figure Sure sent, and says when categories were given too much")
  func rows() {
    let rows = BudgetOverviewCard.rows(Self.overview())
    #expect(rows.map(\.label) == [
      "Income expected", "Income so far", "Budget for the month", "Spent, in a category or not", "Not given to a category"
    ])
    #expect(rows.map(\.value) == [240_000, 215_000, 120_000, 81_245, 10_000].map {
      FinanceFormatters.currency(Money(minorUnits: $0, currency: Self.usd))
    })
    #expect(rows.allSatisfy { !$0.isOver })

    let over = BudgetOverviewCard.rows(Self.overview(leftCents: -10_000)).last
    #expect(over == BudgetOverviewCard.Row(
      label: "Given to categories over the budget",
      value: FinanceFormatters.currency(Money(minorUnits: 10_000, currency: Self.usd)), isOver: true
    ))

    #expect(BudgetOverviewCard.rows(Self.overview(leftCents: nil)).count == 4)
    #expect(BudgetOverviewCard.rows(BudgetOverview(budgetID: Self.budgetID)).isEmpty)
    #expect(BudgetOverview(budgetID: Self.budgetID).isEmpty)
  }
}

@MainActor
private final class BudgetOverviewClientFake: BudgetOverviewClient {
  var results: [Result<BudgetOverview?, any Error>]
  var beforeAnswer: (() -> Void)?

  init(results: [Result<BudgetOverview?, any Error>]) { self.results = results }

  func fetchBudgetOverview() async throws -> BudgetOverview? {
    beforeAnswer?()
    return try results.removeFirst().get()
  }
}
