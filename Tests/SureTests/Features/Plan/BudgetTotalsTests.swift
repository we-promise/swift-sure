import Foundation
import Testing
@testable import Sure

@Suite("Whole-budget totals")
struct BudgetTotalsTests {
  private let usd = CurrencyCode("USD")!

  private func overview() throws -> BudgetOverview {
    BudgetOverview(
      budgetID: UUID(uuidString: "00000000-0000-4000-8000-000000000602")!,
      startDate: try LocalDate(year: 2026, month: 8, day: 1),
      endDate: try LocalDate(year: 2026, month: 8, day: 31), currency: usd,
      budgetedSpending: Money(minorUnits: 50_000, currency: usd),
      actualSpending: Money(minorUnits: 10_000, currency: usd),
      availableToSpend: Money(minorUnits: 40_000, currency: usd)
    )
  }

  @Test("The signed balance comes directly from the detail", arguments: [Int64(-1), 0, 40_000])
  func balance(_ amount: Int64) throws {
    var detail = try overview()
    detail.availableToSpend = Money(minorUnits: amount, currency: usd)
    let totals = try #require(BudgetTotals(detail))
    #expect(totals.remaining.minorUnits == amount)
    #expect(totals.spent == detail.actualSpending)
    #expect(totals.limit == detail.budgetedSpending)
  }

  @Test("Incomplete or mixed figures have no headline")
  func incomplete() throws {
    for key in [\BudgetOverview.availableToSpend, \.budgetedSpending, \.actualSpending] {
      var detail = try overview()
      detail[keyPath: key] = nil
      #expect(BudgetTotals(detail) == nil)
      detail[keyPath: key] = Money(minorUnits: 1, currency: CurrencyCode("EUR")!)
      #expect(BudgetTotals(detail) == nil)
    }
  }
}
