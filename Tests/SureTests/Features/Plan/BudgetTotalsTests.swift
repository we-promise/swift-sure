import Foundation
import Testing
@testable import Sure

@Suite("Budget totals")
struct BudgetTotalsTests {
  private let usd = CurrencyCode("USD")!

  private func category(spent: Int64, limit: Int64, currency: CurrencyCode? = nil) -> BudgetCategory {
    BudgetCategory(
      id: UUID(), name: "Category", symbol: "cart",
      spent: Money(minorUnits: spent, currency: currency ?? usd),
      limit: Money(minorUnits: limit, currency: currency ?? usd)
    )
  }

  @Test("Categories add up to one spent and one limit")
  func sums() throws {
    let totals = try #require(BudgetTotals(categories: [
      category(spent: 12_500, limit: 50_000),
      category(spent: 2_500, limit: 10_000)
    ]))

    #expect(totals.spent == Money(minorUnits: 15_000, currency: usd))
    #expect(totals.limit == Money(minorUnits: 60_000, currency: usd))
    #expect(totals.remaining == Money(minorUnits: 45_000, currency: usd))
  }

  @Test("Spending past the limit leaves a negative remainder")
  func overBudget() throws {
    let totals = try #require(BudgetTotals(categories: [category(spent: 70_000, limit: 50_000)]))

    #expect(totals.remaining == Money(minorUnits: -20_000, currency: usd))
  }

  @Test("Mixed currencies have no total")
  func mixedCurrencies() {
    let totals = BudgetTotals(categories: [
      category(spent: 100, limit: 500),
      category(spent: 100, limit: 500, currency: CurrencyCode("EUR")!)
    ])

    #expect(totals == nil)
  }
}
