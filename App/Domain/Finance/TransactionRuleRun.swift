import Foundation

/// One time Sure ran a rule over the household's transactions.
struct TransactionRuleRun: Equatable, Identifiable, Sendable {
  enum Outcome: Equatable, Sendable {
    case pending, success, failed
    /// A status this build does not know, as the server wrote it.
    case other(String)
  }

  enum Trigger: Equatable, Sendable {
    case manual, scheduled
    /// A trigger this build does not know, as the server wrote it.
    case other(String)
  }

  var id: UUID
  var ruleID: UUID
  /// The rule's name when it ran. Nil for a rule without one.
  var ruleName: String?
  var trigger: Trigger
  var outcome: Outcome
  var transactionsQueued: Int
  var transactionsProcessed: Int
  var transactionsModified: Int
  var executedAt: Date
  var errorMessage: String?
}
