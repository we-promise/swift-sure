import Foundation

/// Reporting values are calculated by Sure, including account eligibility and FX.
struct CashFlow: Equatable, Sendable {
  var month: SpendingMonth
  var asOf: LocalDate
  var timeZone: String
  var income: DecimalMoney
  var spending: DecimalMoney
  var netSavings: DecimalMoney
  var savingsRate: Decimal?
  var comparison: SpendingComparison
  /// Where the month's money came from and went, when Sure sent a graph this
  /// client could read. Absent in summaries cached before the graph was asked for.
  var sankey: CashFlowGraph? = nil
}

protocol CashFlowProviding: Sendable {
  func fetchSummary(for month: SpendingMonth) async throws -> CashFlow
}
