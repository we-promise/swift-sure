import Foundation

/// The writes a Sure server takes for transactions.
protocol TransactionEditingClient {
  func fetchCategories() async throws -> [TransactionCategory]
  func createTransaction(_ draft: TransactionDraft, accountID: UUID) async throws -> FinanceTransaction
  func updateTransaction(id: UUID, _ draft: TransactionDraft) async throws -> FinanceTransaction
  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction
  func deleteTransaction(id: UUID) async throws
}
