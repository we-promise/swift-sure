import Foundation

/// One page of a paginated investments collection.
protocol InvestmentPageDTO: Decodable {
  associatedtype Item
  var items: [Item] { get }
  var pagination: PaginationDTO { get }
}

extension SureAPITransport {
  /// Reads every page of a collection, 100 at a time, and takes none of it
  /// unless the pages agree with one another and add up to the promised total.
  func investmentPages<Page: InvestmentPageDTO>(
    _ type: Page.Type, path: String, query: [URLQueryItem] = []
  ) async throws -> [Page.Item] {
    var page = 1
    var first: PaginationDTO?
    var items: [Page.Item] = []
    while true {
      try Task.checkCancellation()
      let response = try await send(APIRequest<Page>(
        method: .get,
        pathComponents: ["api", "v1", path],
        queryItems: [
          URLQueryItem(name: "page", value: String(page)),
          URLQueryItem(name: "per_page", value: "100")
        ] + query
      ))
      try response.pagination.validate(requestedPage: page, itemCount: response.items.count, first: first)
      first = first ?? response.pagination
      items += response.items
      guard page < response.pagination.totalPages else {
        guard items.count == response.pagination.totalCount else { throw SureAPIError.decoding }
        return items
      }
      page += 1
    }
  }
}
