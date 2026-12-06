import Foundation

/// The newest syncs Sure lists, and how many it has kept in all.
struct SyncHistoryPage: Equatable, Sendable {
  var syncs: [SyncRecord]
  var totalCount: Int
}
