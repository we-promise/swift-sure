import Foundation

/// One export of everything the family has in Sure.
struct DataExport: Equatable, Identifiable, Sendable {
  enum Status: String, Equatable, Sendable {
    case pending, processing, completed, failed
  }

  var id: UUID
  var status: Status
  var filename: String
  /// True once the file can be fetched.
  var isDownloadable: Bool
  var byteSize: Int?
  var createdAt: Date
  var updatedAt: Date

  var isFinished: Bool { status == .completed || status == .failed }
}
