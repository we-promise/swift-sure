import Foundation

/// One row of an import as Sure read it, with what is wrong with it. The
/// fields are the file's own text: nothing here is parsed as money or a date.
struct ImportRow: Equatable, Identifiable, Sendable {
  var id: UUID
  var number: Int
  var isValid: Bool
  var errors: [String]
  var date: String?
  var name: String?
  var amount: String?
  var currency: String?
  var account: String?
  var category: String?
}
