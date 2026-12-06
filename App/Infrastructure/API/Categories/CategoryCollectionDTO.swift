import Foundation

struct CategoryCollectionDTO: Decodable {
  var categories: [CategoryDTO]
  var pagination: PaginationDTO

  struct CategoryDTO: Decodable {
    var id: UUID
    var name: String
  }
}
