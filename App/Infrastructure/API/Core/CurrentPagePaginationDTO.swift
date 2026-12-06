/// The page block Sure sends with imports and their rows. It names the page
/// `current_page`, where most collections say `page`.
struct CurrentPagePaginationDTO: Decodable, Equatable {
  var currentPage: Int
  var perPage: Int
  var totalCount: Int
  var totalPages: Int

  enum CodingKeys: String, CodingKey {
    case currentPage = "current_page"
    case perPage = "per_page"
    case totalCount = "total_count"
    case totalPages = "total_pages"
  }

  /// Checks one page against what was asked for and what the first page
  /// promised, so a short or shifted page is never taken as complete. An
  /// empty collection may report no pages or one.
  func validate(requestedPage: Int, itemCount: Int, first: CurrentPagePaginationDTO?) throws {
    guard currentPage == requestedPage, perPage > 0, perPage <= 100,
          totalCount >= 0, itemCount <= perPage,
          first == nil || (totalCount == first?.totalCount && totalPages == first?.totalPages) else {
      throw SureAPIError.decoding
    }
    if totalCount == 0 {
      guard requestedPage == 1, itemCount == 0, totalPages <= 1 else { throw SureAPIError.decoding }
    } else {
      guard totalPages == ((totalCount - 1) / perPage) + 1,
            requestedPage <= totalPages, itemCount > 0 else { throw SureAPIError.decoding }
    }
  }
}
