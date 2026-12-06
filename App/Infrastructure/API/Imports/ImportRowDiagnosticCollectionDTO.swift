import Foundation

/// `GET /api/v1/imports/{id}/rows`. The mapping block is not read: the app
/// shows what each row says and what is wrong with it.
struct ImportRowDiagnosticCollectionDTO: Decodable {
  var data: [ImportRowDiagnosticDTO]
  var meta: CurrentPagePaginationDTO
}

struct ImportRowDiagnosticDTO: Decodable {
  var id: UUID
  var rowNumber: Int
  var valid: Bool
  var errors: [String]
  var fields: FieldsDTO

  struct FieldsDTO: Decodable {
    var account: String?
    var date: String?
    var amount: String?
    var currency: String?
    var name: String?
    var category: String?
  }

  enum CodingKeys: String, CodingKey {
    case id, valid, errors, fields
    case rowNumber = "row_number"
  }
}
