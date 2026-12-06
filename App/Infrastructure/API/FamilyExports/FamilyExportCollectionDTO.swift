import Foundation

/// `GET /api/v1/family_exports`, and the single export the other calls answer with.
struct FamilyExportCollectionDTO: Decodable {
  var data: [FamilyExportDTO]
  var meta: PaginationDTO
}

struct FamilyExportResponseDTO: Decodable {
  var data: FamilyExportDTO
}

struct FamilyExportDTO: Decodable {
  var id: UUID
  var status: String
  var filename: String
  var downloadable: Bool
  var downloadPath: String?
  var file: FileDTO
  var createdAt: Date
  var updatedAt: Date

  struct FileDTO: Decodable {
    var attached: Bool
    var byteSize: Int?
    var contentType: String?

    enum CodingKeys: String, CodingKey {
      case attached
      case byteSize = "byte_size"
      case contentType = "content_type"
    }
  }

  enum CodingKeys: String, CodingKey {
    case id, status, filename, downloadable, file
    case downloadPath = "download_path"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}
