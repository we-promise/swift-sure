import Foundation

/// A rule Sure runs over transactions: when its conditions hold, its actions
/// are applied. Rules are made in Sure on the web; the app only reads them.
struct TransactionRule: Equatable, Identifiable, Sendable {
  var id: UUID
  var name: String?
  var isActive: Bool
  /// The first day of transactions the rule applies to, when Sure has one.
  var effectiveDate: LocalDate?
  var conditions: [TransactionRuleCondition]
  var actions: [TransactionRuleAction]
}

/// One test of a rule. Sure names the kinds and comparisons with its own keys
/// and may add more, so both are kept as the server wrote them.
struct TransactionRuleCondition: Equatable, Identifiable, Sendable {
  var id: UUID
  var kind: String
  var comparison: String
  var value: String?
  /// The tests inside a group. Empty for a plain test.
  var subConditions: [TransactionRuleCondition]
}

/// One thing a rule does, under the server's own key for it.
struct TransactionRuleAction: Equatable, Identifiable, Sendable {
  var id: UUID
  var kind: String
  var value: String?
}
