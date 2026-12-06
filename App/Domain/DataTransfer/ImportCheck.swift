/// What Sure says about a file before it is imported. Nothing is saved on
/// the server by asking.
struct ImportCheck: Equatable, Sendable {
  struct Problem: Equatable, Sendable {
    var code: String
    var message: String
  }

  var isValid: Bool
  var rowsCount: Int
  /// Sure exports only.
  var validRowsCount: Int?
  /// Sure exports only.
  var invalidRowsCount: Int?
  /// The column names Sure found in a CSV.
  var headers: [String]
  var requiredHeaders: [String]
  var missingRequiredHeaders: [String]
  var problems: [Problem]
  var warnings: [String]
}
