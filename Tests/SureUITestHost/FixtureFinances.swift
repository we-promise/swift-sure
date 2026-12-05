import Foundation

/// Made-up totals and a budget for the Home and Plan screens.
enum FixtureFinances {
  private static let usd = CurrencyCode("USD")!

  static let balanceSheet = BalanceSheetRecord(
    currency: usd,
    netWorth: DecimalMoney(amount: Decimal(string: "48210.37")!, currency: usd),
    assets: DecimalMoney(amount: Decimal(string: "61455.12")!, currency: usd),
    liabilities: DecimalMoney(amount: Decimal(string: "13244.75")!, currency: usd)
  )

  static func summary(for month: SpendingMonth, comparison: SpendingComparison) -> CashFlow {
    CashFlow(
      month: month, asOf: comparison.asOf, timeZone: "UTC",
      income: DecimalMoney(amount: Decimal(string: "3203.12")!, currency: usd),
      spending: DecimalMoney(amount: Decimal(string: "2140.65")!, currency: usd),
      netSavings: DecimalMoney(amount: Decimal(string: "1062.47")!, currency: usd),
      savingsRate: Decimal(string: "0.33"),
      comparison: comparison
    )
  }

  /// One category under, one close to and one over its limit.
  static let budget: [BudgetCategory] = [
    category(1, "Groceries", "cart", spent: 31_240, limit: 60_000),
    category(2, "Eating out", "fork.knife", spent: 18_950, limit: 20_000),
    category(3, "Transport", "fuelpump", spent: 16_480, limit: 12_000),
    category(4, "Subscriptions", "play.rectangle", spent: 4_647, limit: 8_000)
  ]

  private static func category(
    _ number: Int, _ name: String, _ symbol: String, spent: Int64, limit: Int64
  ) -> BudgetCategory {
    BudgetCategory(
      id: UUID(uuidString: "00000000-0000-4000-8000-00000000080\(number)")!,
      name: name, symbol: symbol,
      spent: Money(minorUnits: spent, currency: usd),
      limit: Money(minorUnits: limit, currency: usd)
    )
  }
}
