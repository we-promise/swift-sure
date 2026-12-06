import Foundation

/// Balance history, recorded values and sync status are read and written
/// live. None of it is cached: a downloaded balance line or sync list could
/// pass for today's, and a failed write must never look as if it went through.
extension CachedFinanceRepository: AccountValuesClient, SyncStatusClient {
  func fetchValuations(accountID: UUID) async throws -> [AccountValuation] {
    try await liveAccountValues { try await $0.fetchValuations(accountID: accountID) }
  }

  func createValuation(_ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    try await liveAccountValues { try await $0.createValuation(draft, accountID: accountID) }
  }

  func updateValuation(id: UUID, _ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    try await liveAccountValues { try await $0.updateValuation(id: id, draft, accountID: accountID) }
  }

  func fetchBalances(_ request: AccountBalanceRequest) async throws -> [AccountBalancePoint] {
    try await liveAccountValues { try await $0.fetchBalances(request) }
  }

  func fetchLatestSync() async throws -> SyncRecord? {
    try await liveAccountValues { try await $0.fetchLatestSync() }
  }

  func fetchRecentSyncs() async throws -> SyncHistoryPage {
    try await liveAccountValues { try await $0.fetchRecentSyncs() }
  }
}
