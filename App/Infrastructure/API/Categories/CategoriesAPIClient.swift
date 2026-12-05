import Foundation

struct CategoriesAPIClient {
  var transport: SureAPITransport

  func fetchAll() async throws -> [TransactionCategory] {
    var page = 1
    var first: PaginationDTO?
    var categories: [TransactionCategory] = []
    while true {
      try Task.checkCancellation()
      let response = try await transport.send(APIRequest<CategoryCollectionDTO>(
        method: .get,
        pathComponents: ["api", "v1", "categories"],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ]
      ))
      try response.pagination.validate(requestedPage: page, itemCount: response.categories.count, first: first)
      first = first ?? response.pagination
      categories += response.categories.map { TransactionCategory(id: $0.id, name: $0.name) }
      guard page < response.pagination.totalPages else {
        guard categories.count == response.pagination.totalCount else { throw SureAPIError.decoding }
        return categories
      }
      page += 1
    }
  }
}
