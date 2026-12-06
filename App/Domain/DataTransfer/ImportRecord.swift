import Foundation

/// One import as Sure lists it.
struct ImportRecord: Equatable, Identifiable, Sendable {
  enum Status: String, Equatable, Sendable {
    case pending, importing, complete, failed, reverting
    case revertFailed = "revert_failed"
  }

  var id: UUID
  /// Sure's name for the kind of import, such as `TransactionImport`.
  var typeName: String
  var status: Status
  var createdAt: Date
  var updatedAt: Date
  /// The account the rows go into, when the import is tied to one.
  var accountID: UUID?
  /// Rows read from the file. Nil when Sure does not say.
  var rowsCount: Int?
  /// Sure's own words for why the import failed.
  var error: String?
  var isUploaded: Bool
  var isConfigured: Bool
  /// True once nothing more will happen to it.
  var isTerminal: Bool
}
