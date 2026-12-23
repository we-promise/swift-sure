import Foundation

/// The month's budget as a whole, as Sure works it out: income as well as
/// spending, and what has not been given to a category. A figure Sure did not
/// send is nil.
struct BudgetOverview: Equatable, Sendable {
  var budgetID: UUID
  var startDate: LocalDate
  var endDate: LocalDate
  var currency: CurrencyCode
  var expectedIncome: Money?
  var actualIncome: Money?
  /// The spending budget set for the month, which may be more than the
  /// categories add up to.
  var budgetedSpending: Money?
  /// Everything spent in the month, in a budgeted category or not.
  var actualSpending: Money?
  /// What is left of the month's budget once every category has its share.
  /// Negative when the categories were given more than the budget.
  var availableToAllocate: Money?
  /// What the entire budget can still spend. Negative means over budget.
  var availableToSpend: Money?

  var isEmpty: Bool {
    expectedIncome == nil && actualIncome == nil && budgetedSpending == nil
      && actualSpending == nil && availableToAllocate == nil && availableToSpend == nil
  }
}
