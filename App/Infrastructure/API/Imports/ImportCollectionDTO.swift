import Foundation

/// `GET /api/v1/imports`.
struct ImportCollectionDTO: Decodable {
  var data: [ImportSummaryDTO]
  var meta: CurrentPagePaginationDTO
}

struct ImportSummaryDTO: Decodable {
  var id: UUID
  var type: String
  var status: String
  var createdAt: Date
  var updatedAt: Date
  var accountID: UUID?
  var rowsCount: Int?
  var error: String?
  var statusDetail: ImportStatusSummaryDTO

  enum CodingKeys: String, CodingKey {
    case id, type, status, error
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case accountID = "account_id"
    case rowsCount = "rows_count"
    case statusDetail = "status_detail"
  }
}

struct ImportStatusSummaryDTO: Decodable {
  var uploaded: Bool
  var configured: Bool
  var terminal: Bool
}
