extension PaginationDTO {
  /// Checks one page of a collection against what was asked for and what the
  /// first page promised, so a short or shifted page is never taken as complete.
  func validate(requestedPage: Int, itemCount: Int, first: PaginationDTO?) throws {
    guard page == requestedPage, perPage > 0, perPage <= 100,
          totalCount >= 0, itemCount <= perPage,
          first == nil || (totalCount == first?.totalCount && totalPages == first?.totalPages),
          totalPages == (totalCount == 0 ? 1 : ((totalCount - 1) / perPage) + 1) else {
      throw SureAPIError.decoding
    }
    if totalCount == 0 {
      guard requestedPage == 1, itemCount == 0 else { throw SureAPIError.decoding }
    } else {
      guard requestedPage <= totalPages, itemCount > 0 else { throw SureAPIError.decoding }
    }
  }
}
