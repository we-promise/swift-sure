import Foundation

/// What an account's own screen reads and writes on a Sure server: the
/// values recorded for it and its balance day by day.
protocol AccountValuesClient {
  /// Every value recorded for the account, newest first.
  func fetchValuations(accountID: UUID) async throws -> [AccountValuation]
  func createValuation(_ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation
  func updateValuation(id: UUID, _ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation
  /// The account's daily balances in the window, oldest first.
  func fetchBalances(_ request: AccountBalanceRequest) async throws -> [AccountBalancePoint]
}
