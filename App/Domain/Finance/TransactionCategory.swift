import Foundation

/// A category a transaction can be filed under.
struct TransactionCategory: Equatable, Identifiable, Sendable {
  var id: UUID
  var name: String
}
