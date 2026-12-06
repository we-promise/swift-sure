/// One page of an import's rows and how many there are in all.
struct ImportRowPage: Equatable, Sendable {
  var rows: [ImportRow]
  var page: Int
  var totalPages: Int
  var totalCount: Int
}
