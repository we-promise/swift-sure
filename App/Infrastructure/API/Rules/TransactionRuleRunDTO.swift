import Foundation

/// `RuleRun` in Sure's OpenAPI document.
struct TransactionRuleRunDTO: Decodable {
  var id: UUID
  var ruleID: UUID
  var ruleName: String?
  var executionType: String
  var status: String
  var transactionsQueued: Int
  var transactionsProcessed: Int
  var transactionsModified: Int
  var pendingJobsCount: Int
  var executedAt: Date
  var errorMessage: String?

  enum CodingKeys: String, CodingKey {
    case id, status
    case ruleID = "rule_id"
    case ruleName = "rule_name"
    case executionType = "execution_type"
    case transactionsQueued = "transactions_queued"
    case transactionsProcessed = "transactions_processed"
    case transactionsModified = "transactions_modified"
    case pendingJobsCount = "pending_jobs_count"
    case executedAt = "executed_at"
    case errorMessage = "error_message"
  }

  func run() throws -> TransactionRuleRun {
    // Counts are documented as zero or more; a negative one is not a count.
    guard transactionsQueued >= 0, transactionsProcessed >= 0,
          transactionsModified >= 0, pendingJobsCount >= 0 else {
      throw SureAPIError.decoding
    }
    let trigger: TransactionRuleRun.Trigger = switch executionType {
    case "manual": .manual
    case "scheduled": .scheduled
    default: .other(executionType)
    }
    let outcome: TransactionRuleRun.Outcome = switch status {
    case "pending": .pending
    case "success": .success
    case "failed": .failed
    default: .other(status)
    }
    let name = ruleName?.trimmingCharacters(in: .whitespacesAndNewlines)
    let message = errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
    return TransactionRuleRun(
      id: id, ruleID: ruleID,
      ruleName: name?.isEmpty == false ? name : nil,
      trigger: trigger, outcome: outcome,
      transactionsQueued: transactionsQueued,
      transactionsProcessed: transactionsProcessed,
      transactionsModified: transactionsModified,
      executedAt: executedAt,
      errorMessage: message?.isEmpty == false ? message : nil
    )
  }
}

/// `RuleRunCollection`: one page of runs.
struct TransactionRuleRunCollectionDTO: Decodable {
  var data: [TransactionRuleRunDTO]
  var meta: RulePageMetaDTO
}
