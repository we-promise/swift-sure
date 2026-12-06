import Foundation

/// `GET /api/v1/syncs`. Its pagination is under `meta`.
struct SyncCollectionDTO: Decodable {
  var data: [SyncDTO]
  var meta: PaginationDTO
}

/// `GET /api/v1/syncs/latest`. `data` is null when nothing has synced yet.
struct SyncResponseDTO: Decodable {
  var data: SyncDTO?
}

struct SyncDTO: Decodable {
  var id: UUID
  var status: String
  var inProgress: Bool
  var terminal: Bool
  var syncable: SyncableDTO
  var parentID: UUID?
  var childrenCount: Int
  var syncingAt: Date?
  var completedAt: Date?
  var failedAt: Date?
  var error: ErrorDTO?
  var createdAt: Date

  struct SyncableDTO: Decodable {
    var type: String
    var id: UUID
    var name: String?
  }

  struct ErrorDTO: Decodable {
    var message: String
  }

  enum CodingKeys: String, CodingKey {
    case id, status, terminal, syncable, error
    case inProgress = "in_progress"
    case parentID = "parent_id"
    case childrenCount = "children_count"
    case syncingAt = "syncing_at"
    case completedAt = "completed_at"
    case failedAt = "failed_at"
    case createdAt = "created_at"
  }
}
