import Foundation

struct FinanceDataSnapshot {
  var serverURL: URL
  var connectionIdentity: String
  var balanceSheet: BalanceSheetRecord?
  var accounts: [FinanceAccount]
  var transactions: [FinanceTransaction]
  var budgets: [BudgetCategory]
  var budgetOverview: BudgetOverview?
  var insights: [BackendInsight]
  var lastUpdated: Date?

  var budget: BudgetSnapshot {
    get { BudgetSnapshot(categories: budgets, overview: budgetOverview) }
    set {
      budgets = newValue.categories
      budgetOverview = newValue.overview
    }
  }
}
