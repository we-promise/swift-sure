import Foundation

/// One tag from `/api/v1/tags`. The list is a bare array of these.
struct TagDetailDTO: Decodable {
  var id: UUID
  var name: String
  var color: String
}
