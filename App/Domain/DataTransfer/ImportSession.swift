import Foundation

/// A Sure export being sent to Sure in ordered parts.
struct ImportSession: Equatable, Identifiable, Sendable {
  enum Status: String, Equatable, Sendable {
    case pending, importing, complete, failed
  }

  var id: UUID
  var status: Status
  var expectedChunks: Int?
  /// The sequence numbers of the parts Sure already holds.
  var uploadedSequences: [Int]
  /// Sure's counts for each kind of record, in Sure's own words.
  var summary: [String: [String: Int]]

  var isFinished: Bool { status == .complete || status == .failed }
}
