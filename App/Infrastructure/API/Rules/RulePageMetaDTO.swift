import Foundation

/// The page block of Sure's rule and rule-run collections, which sits under
/// `meta` with its own key names instead of the usual `pagination`.
struct RulePageMetaDTO: Decodable, Equatable {
  var currentPage: Int
  var totalPages: Int
  var totalCount: Int
  var perPage: Int

  enum CodingKeys: String, CodingKey {
    case currentPage = "current_page"
    case totalPages = "total_pages"
    case totalCount = "total_count"
    case perPage = "per_page"
  }

  /// Checks one page against what was asked for and what the first page
  /// promised, so a short or shifted page is never taken as complete. An empty
  /// collection may report no pages or one.
  func validate(requestedPage: Int, itemCount: Int, first: RulePageMetaDTO?) throws {
    guard currentPage == requestedPage, perPage > 0, perPage <= 100,
          totalCount >= 0, itemCount <= perPage,
          first == nil || (totalCount == first?.totalCount && totalPages == first?.totalPages) else {
      throw SureAPIError.decoding
    }
    if totalCount == 0 {
      guard requestedPage == 1, itemCount == 0, totalPages == 0 || totalPages == 1 else {
        throw SureAPIError.decoding
      }
    } else {
      guard totalPages == ((totalCount - 1) / perPage) + 1,
            requestedPage <= totalPages, itemCount > 0 else {
        throw SureAPIError.decoding
      }
    }
  }
}
