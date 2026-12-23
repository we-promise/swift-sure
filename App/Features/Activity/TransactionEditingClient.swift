import Foundation

/// The writes a Sure server takes for transactions.
///
/// It also carries the tag, merchant and transfer calls, so the one live
/// client the app builds serves every screen that enriches transactions.
/// Stores still ask for the narrow protocol they need.
protocol TransactionEditingClient: TagsClient, MerchantsClient, TransfersClient {
  func fetchCategories() async throws -> [TransactionCategory]
  func createCategory(name: String) async throws -> TransactionCategory
  func createTransaction(_ draft: TransactionDraft, accountID: UUID, externalID: UUID) async throws -> FinanceTransaction
  func updateTransaction(id: UUID, _ changes: TransactionUpdate) async throws -> FinanceTransaction
  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction
  /// Replaces the transaction's tags. An empty list clears them.
  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction
  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction
  func deleteTransaction(id: UUID) async throws
}
