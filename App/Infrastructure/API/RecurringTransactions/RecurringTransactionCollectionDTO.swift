import Foundation

struct RecurringTransactionCollectionDTO: Decodable {
  var recurringTransactions: [RecurringTransactionDTO]
  var pagination: PaginationDTO

  enum CodingKeys: String, CodingKey {
    case recurringTransactions = "recurring_transactions"
    case pagination
  }
}

struct RecurringTransactionDTO: Decodable {
  var id: UUID
  var amountCents: Int64
  var currency: String
  var expectedDayOfMonth: Int
  var nextExpectedDate: LocalDate
  var status: String
  var occurrenceCount: Int
  var name: String?
  var paymentURL: String?
  var autopay: Bool?
  var notes: String?
  var billType: String?
  var recurrenceRules: [RuleDTO]?
  var expectedAmountMinCents: Int64?
  var expectedAmountMaxCents: Int64?
  var account: TransactionCollectionDTO.AccountDTO?
  var merchant: TransactionCollectionDTO.MerchantDTO?

  struct RuleDTO: Decodable {
    var frequency: String?
    var interval: Int?
  }

  enum CodingKeys: String, CodingKey {
    case id, currency, status, name, autopay, notes, account, merchant
    case amountCents = "amount_cents"
    case expectedDayOfMonth = "expected_day_of_month"
    case nextExpectedDate = "next_expected_date"
    case occurrenceCount = "occurrence_count"
    case paymentURL = "payment_url"
    case billType = "bill_type"
    case recurrenceRules = "recurrence_rules"
    case expectedAmountMinCents = "expected_amount_min_cents"
    case expectedAmountMaxCents = "expected_amount_max_cents"
  }
}

/// The body of `POST /api/v1/recurring_transactions` for a bill entered by hand.
struct RecurringTransactionCreateDTO: Encodable {
  var recurringTransaction: Fields

  struct Fields: Encodable {
    var accountID: String
    var name: String
    var amount: Decimal
    var currency: String
    var expectedDayOfMonth: Int
    var lastOccurrenceDate: LocalDate
    var nextExpectedDate: LocalDate
    var status = "active"
    var manual = true
    var autopay: Bool

    enum CodingKeys: String, CodingKey {
      case name, amount, currency, status, manual, autopay
      case accountID = "account_id"
      case expectedDayOfMonth = "expected_day_of_month"
      case lastOccurrenceDate = "last_occurrence_date"
      case nextExpectedDate = "next_expected_date"
    }
  }

  enum CodingKeys: String, CodingKey {
    case recurringTransaction = "recurring_transaction"
  }
}

/// The body of `PATCH /api/v1/recurring_transactions/:id` when only the
/// status changes.
struct RecurringTransactionStatusDTO: Encodable {
  var recurringTransaction: Fields

  struct Fields: Encodable {
    var status: String
  }

  enum CodingKeys: String, CodingKey {
    case recurringTransaction = "recurring_transaction"
  }
}
