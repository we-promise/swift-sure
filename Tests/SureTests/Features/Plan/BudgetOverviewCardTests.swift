import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Budget overview card")
struct BudgetOverviewCardTests {
  private static let usd = CurrencyCode("USD")!
  private static let budgetID = UUID(uuidString: "00000000-0000-4000-8000-000000000602")!

  private static func overview(spentCents: Int64 = 81_245, leftCents: Int64? = 10_000) -> BudgetOverview {
    BudgetOverview(
      budgetID: budgetID, startDate: try! LocalDate(year: 2026, month: 8, day: 1),
      endDate: try! LocalDate(year: 2026, month: 8, day: 31), currency: usd,
      expectedIncome: Money(minorUnits: 240_000, currency: usd),
      actualIncome: Money(minorUnits: 215_000, currency: usd),
      budgetedSpending: Money(minorUnits: 120_000, currency: usd),
      actualSpending: Money(minorUnits: spentCents, currency: usd),
      availableToAllocate: leftCents.map { Money(minorUnits: $0, currency: usd) }
    )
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
    let empty = BudgetOverview(budgetID: Self.budgetID, startDate: Self.overview().startDate,
      endDate: Self.overview().endDate, currency: Self.usd)
    #expect(BudgetOverviewCard.rows(empty).isEmpty)
    #expect(empty.isEmpty)
  }
}
