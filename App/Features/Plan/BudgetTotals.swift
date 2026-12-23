/// Whole-budget figures from one Sure detail. A parent includes its children,
/// and inherited limits and category rollover are not additional funding.
struct BudgetTotals: Equatable {
  let spent: Money
  let limit: Money
  let remaining: Money

  init?(_ overview: BudgetOverview) {
    guard let spent = overview.actualSpending, let limit = overview.budgetedSpending,
          let remaining = overview.availableToSpend, remaining.magnitude != nil,
          [spent, limit, remaining].allSatisfy({ $0.currency == overview.currency }) else { return nil }
    self.spent = spent
    self.limit = limit
    self.remaining = remaining
  }
}
