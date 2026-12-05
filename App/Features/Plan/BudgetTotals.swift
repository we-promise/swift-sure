import Foundation

/// What a budget's categories add up to. Nil when they use more than one
/// currency, where a single total would be wrong.
struct BudgetTotals: Equatable {
  var spent: Money
  var limit: Money

  init?(categories: [BudgetCategory]) {
    guard let spent = MoneyBreakdown(aggregating: categories.map(\.spent)).singleAmount,
          let limit = MoneyBreakdown(aggregating: categories.map(\.limit)).singleAmount,
          spent.currency == limit.currency else { return nil }
    self.spent = spent
    self.limit = limit
  }

  /// The limit less what was spent: negative once the budget is passed.
  var remaining: Money? { limit.subtracting(spent) }
}
