/// A location and contract rule, never a source identifier or financial value.
public struct FinanceKitEventValidationIssue: Equatable, Sendable {
  public enum Field: String, Sendable {
    case batch
    case accountName = "account.display_name"
    case institutionName = "account.institution_name"
    case accountDescription = "account.account_description"
    case observedAt = "balance.observed_at"
    case transactionDescription = "transaction.transaction_description"
    case originalDescription = "transaction.original_transaction_description"
    case merchantName = "transaction.merchant_name"
    case transactionType = "transaction.transaction_type"
    case status = "transaction.status"
    case transactedAt = "transaction.transacted_at"
    case postedAt = "transaction.posted_at"
    case identity
  }

  public enum Rule: Sendable {
    case requiredForBooked, nonblank, textLimit(Int), supportedStatus, notAfterCapture, uniqueIdentity, readablePayload
  }

  public var eventIndex: Int?
  public var field: Field
  public var rule: Rule

  public init(eventIndex: Int? = nil, field: Field, rule: Rule) {
    self.eventIndex = eventIndex
    self.field = field
    self.rule = rule
  }
}

extension FinanceKitEventValidationIssue.Rule: Equatable { }
