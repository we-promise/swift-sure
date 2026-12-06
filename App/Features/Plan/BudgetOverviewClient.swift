import Foundation

protocol BudgetOverviewClient {
  /// The current budget's whole-month figures. Nil when no budget is current.
  func fetchBudgetOverview() async throws -> BudgetOverview?
}
