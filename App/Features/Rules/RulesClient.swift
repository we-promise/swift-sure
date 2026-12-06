import Foundation

protocol RulesClient {
  /// Every rule the household has, on or off.
  func fetchRules() async throws -> [TransactionRule]
  /// One rule as Sure has it now.
  func fetchRule(id: UUID) async throws -> TransactionRule
  /// The times rules have run, newest first as Sure lists them. Given a rule,
  /// only that rule's runs.
  func fetchRuleRuns(ruleID: UUID?) async throws -> [TransactionRuleRun]
  /// The names of the categories, merchants and tags rules refer to by ID.
  func fetchRuleNames() async throws -> [UUID: String]
}
