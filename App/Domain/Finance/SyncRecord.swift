import Foundation

/// One run of Sure fetching fresh data: for the household, an account or a
/// bank connection.
struct SyncRecord: Equatable, Identifiable, Sendable {
  enum Status: String, Sendable {
    case pending, syncing, completed, failed, stale
  }

  var id: UUID
  var status: Status
  /// What was synced, when Sure names it.
  var subjectName: String?
  /// True for a sync started by another one, such as one account of a
  /// household sync.
  var isPart: Bool
  var createdAt: Date
  var startedAt: Date?
  /// When it completed or failed.
  var finishedAt: Date?
  /// Sure's own short reason for a failure.
  var errorMessage: String?

  var needsAttention: Bool { status == .failed || status == .stale }
}
