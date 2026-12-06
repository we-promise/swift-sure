import Foundation

/// One import with its row counts.
struct ImportDetail: Equatable, Sendable {
  struct Stats: Equatable, Sendable {
    var rows: Int
    var validRows: Int
    var invalidRows: Int
    var mappings: Int
    /// Values in the file Sure could not match to anything yet.
    var unassignedMappings: Int
  }

  var record: ImportRecord
  var isCleaned: Bool
  var isPublishable: Bool
  var isRevertable: Bool
  var stats: Stats
}
