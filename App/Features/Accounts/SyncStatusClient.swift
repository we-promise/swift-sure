import Foundation

/// Sure's own record of when it last fetched fresh data. Read-only: the API
/// has no way to start a sync.
protocol SyncStatusClient {
  /// The sync Sure started last, or nil when it has never synced.
  func fetchLatestSync() async throws -> SyncRecord?
  /// The newest syncs, newest first.
  func fetchRecentSyncs() async throws -> SyncHistoryPage
}
