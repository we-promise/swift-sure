/// The answer to `POST /api/v1/imports/preflight`.
struct ImportPreflightResponseDTO: Decodable {
  var data: ImportPreflightDTO
}

struct ImportPreflightDTO: Decodable {
  var type: String
  var valid: Bool
  var content: ContentDTO
  var stats: StatsDTO
  var headers: [String]?
  var requiredHeaders: [String]?
  var missingRequiredHeaders: [String]?
  var errors: [ErrorDTO]
  var warnings: [String]

  struct ContentDTO: Decodable {
    var filename: String
    var contentType: String
    var byteSize: Int

    enum CodingKeys: String, CodingKey {
      case filename
      case contentType = "content_type"
      case byteSize = "byte_size"
    }
  }

  struct StatsDTO: Decodable {
    var rowsCount: Int
    var validRowsCount: Int?
    var invalidRowsCount: Int?

    enum CodingKeys: String, CodingKey {
      case rowsCount = "rows_count"
      case validRowsCount = "valid_rows_count"
      case invalidRowsCount = "invalid_rows_count"
    }
  }

  struct ErrorDTO: Decodable {
    var code: String
    var message: String
  }

  enum CodingKeys: String, CodingKey {
    case type, valid, content, stats, headers, errors, warnings
    case requiredHeaders = "required_headers"
    case missingRequiredHeaders = "missing_required_headers"
  }
}
