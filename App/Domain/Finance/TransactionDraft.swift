import Foundation

/// What a person typed for a new or edited transaction.
struct TransactionDraft: Equatable, Sendable {
  var name: String
  /// How much, without a sign. `classification` says which way it went.
  var amount: Money
  var classification: TransactionClassification
  var date: LocalDate
  var categoryID: UUID?
  var notes: String
}
