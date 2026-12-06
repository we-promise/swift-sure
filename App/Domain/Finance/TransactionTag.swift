import Foundation

/// A label a person puts on transactions. A transaction can carry several.
struct TransactionTag: Equatable, Identifiable, Sendable {
  var id: UUID
  var name: String
}
