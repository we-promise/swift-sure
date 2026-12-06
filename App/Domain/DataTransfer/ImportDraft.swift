import Foundation

/// A file on its way to Sure and how to read it.
struct ImportDraft: Equatable, Sendable {
  /// Which column of a CSV holds what, by the column's name in the file.
  struct Columns: Equatable, Sendable {
    var date: String?
    var amount: String?
    var name: String?
    var category: String?
    var tags: String?
    var notes: String?
    var account: String?
    var currency: String?
  }

  enum NumberFormat: String, CaseIterable, Equatable, Sendable {
    case commaThousandsDotDecimal = "1,234.56"
    case dotThousandsCommaDecimal = "1.234,56"
    case spaceThousandsCommaDecimal = "1 234,56"
    case commaThousandsNoDecimal = "1,234"
  }

  enum Signage: String, CaseIterable, Equatable, Sendable {
    case inflowsPositive = "inflows_positive"
    case inflowsNegative = "inflows_negative"
  }

  enum Separator: String, CaseIterable, Equatable, Sendable {
    case comma = ","
    case semicolon = ";"
  }

  /// Sure takes at most this much CSV, and this much in one part of a Sure export.
  static let maximumBytes = 10 * 1024 * 1024
  /// Parts of a Sure export stay under that limit with room to spare.
  static let chunkBytes = 8 * 1024 * 1024

  var kind: ImportKind
  var content: String
  var accountID: UUID?
  var columns = Columns()
  /// A `strftime` pattern such as `%m/%d/%Y`.
  var dateFormat: String?
  var numberFormat: NumberFormat?
  var signage: Signage?
  var separator: Separator?
}
