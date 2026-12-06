import Foundation

/// `GET /api/v1/imports/{id}` and the answer to `POST /api/v1/imports`.
/// The configuration and SureImport verification blocks are not read: the app
/// shows neither.
struct ImportResponseDTO: Decodable {
  var data: ImportDetailDTO
}

struct ImportDetailDTO: Decodable {
  var id: UUID
  var type: String
  var status: String
  var createdAt: Date
  var updatedAt: Date
  var accountID: UUID?
  var error: String?
  var statusDetail: StatusDetailDTO
  var stats: StatsDTO

  struct StatusDetailDTO: Decodable {
    var uploaded: Bool
    var configured: Bool
    var terminal: Bool
    var cleaned: Bool
    var publishable: Bool
    var revertable: Bool
  }

  struct StatsDTO: Decodable {
    var rowsCount: Int
    var validRowsCount: Int
    var invalidRowsCount: Int
    var mappingsCount: Int
    var unassignedMappingsCount: Int

    enum CodingKeys: String, CodingKey {
      case rowsCount = "rows_count"
      case validRowsCount = "valid_rows_count"
      case invalidRowsCount = "invalid_rows_count"
      case mappingsCount = "mappings_count"
      case unassignedMappingsCount = "unassigned_mappings_count"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, type, status, error, stats
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case accountID = "account_id"
    case statusDetail = "status_detail"
  }
}
