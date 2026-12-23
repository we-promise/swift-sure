import Foundation

/// Only fields the person changed. Omitted fields keep their current server values.
struct TransactionUpdate: Equatable, Sendable {
  var name: String?
  var amount: Money?
  var classification: TransactionClassification?
  var date: LocalDate?
  var categoryID: UUID?
  var notes: String?
  var merchantID: UUID?
  var tagIDs: [UUID]?
}
