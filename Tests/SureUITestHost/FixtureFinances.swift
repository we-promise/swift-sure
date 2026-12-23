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
      comparison: comparison,
      sankey: cashFlowGraph
    )
  }

  /// Salary through the month's cash flow to five categories, one of them
  /// split further: Rent shows only where the card is wide enough.
  static let cashFlowGraph: CashFlowGraph = {
    func money(_ value: String) -> DecimalMoney { DecimalMoney(amount: Decimal(string: value)!, currency: usd) }
    func node(_ id: String, _ name: String, _ kind: CashFlowGraph.Kind, _ value: String, _ percentage: String,
              _ color: String? = nil) -> CashFlowGraph.Node {
      .init(id: id, name: name, kind: kind, value: Decimal(string: value)!,
        percentage: Decimal(string: percentage)!, categoryColor: color)
    }
    func link(_ source: Int, _ target: Int, _ value: String) -> CashFlowGraph.Link {
      .init(source: source, target: target, value: Decimal(string: value)!, percentage: 0)
    }
    return try! CashFlowGraph(
      income: money("3203.12"), spending: money("2140.65"), netSavings: money("1062.47"),
      nodes: [
        node("cash_flow_node", "Cash Flow", .cashFlow, "3203.12", "100"),
        node("income_salary", "Salary", .income, "3203.12", "100", "#10A861"),
        node("expense_housing", "Housing", .expense, "1400.00", "65.4", "#6172F3"),
        node("expense_sub_rent", "Rent", .expense, "1200.00", "85.71", "#6172F3"),
        node("expense_groceries", "Groceries", .expense, "312.40", "14.59", "#F79009"),
        node("expense_eating_out", "Eating out", .expense, "189.50", "8.85", "#EF4444"),
        node("expense_transport", "Transport", .expense, "164.80", "7.7", "#0EA5E9"),
        node("expense_subscriptions", "Subscriptions", .expense, "73.95", "3.45", "#A855F7"),
        node("surplus_node", "Surplus", .surplus, "1062.47", "33.17")
      ],
      links: [
        link(1, 0, "3203.12"), link(0, 2, "1400.00"), link(2, 3, "1200.00"), link(0, 4, "312.40"),
        link(0, 5, "189.50"), link(0, 6, "164.80"), link(0, 7, "73.95"), link(0, 8, "1062.47")
      ])
  }()

  static func plan(scenario: String) -> BudgetSnapshot {
    if scenario == "plan-legacy" { return BudgetSnapshot(categories: budget) }
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000602")!
    let inherited = scenario == "plan-inherited"
    var rows = budget
    if inherited {
      rows = [category(5, "Food", "fork.knife", spent: 10_000, limit: 50_000),
              category(6, "Groceries", "cart", spent: 10_000, limit: 50_000)]
      rows[1].inheritsParentBudget = true
    }
    for index in rows.indices { rows[index].budgetID = id }
    let left: Int64 = switch scenario {
    case "plan-inherited": 40_000
    case "plan-over": -2_500
    case "plan-zero": 0
    default: 28_683
    }
    let total: Int64 = inherited ? 50_000 : 100_000
    let overview = BudgetOverview(
      budgetID: id, startDate: try! LocalDate(year: 2024, month: 2, day: 1),
      endDate: try! LocalDate(year: 2024, month: 2, day: 29), currency: usd,
      budgetedSpending: Money(minorUnits: total, currency: usd),
      actualSpending: Money(minorUnits: total - left, currency: usd),
      availableToSpend: Money(minorUnits: left, currency: usd)
    )
    return BudgetSnapshot(categories: rows, overview: overview)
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
