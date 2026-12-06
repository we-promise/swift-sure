import Foundation

/// The body of `PATCH /api/v1/recurring_transactions/:id` for an edited bill.
/// Sure accepts the schedule, the biller link, autopay and notes here, not the
/// name, amount or account. A field that was not changed is left out.
struct RecurringTransactionUpdateDTO: Encodable {
  var recurringTransaction: Fields

  struct Fields: Encodable {
    var expectedDayOfMonth: Int?
    var nextExpectedDate: LocalDate?
    /// An empty string clears the link, as Sure documents.
    var paymentURL: String?
    var autopay: Bool?
    /// Empty is sent as null, which clears the notes.
    var notes: String?

    enum CodingKeys: String, CodingKey {
      case autopay, notes
      case expectedDayOfMonth = "expected_day_of_month"
      case nextExpectedDate = "next_expected_date"
      case paymentURL = "payment_url"
    }

    func encode(to encoder: Encoder) throws {
      var container = encoder.container(keyedBy: CodingKeys.self)
      try container.encodeIfPresent(expectedDayOfMonth, forKey: .expectedDayOfMonth)
      try container.encodeIfPresent(nextExpectedDate, forKey: .nextExpectedDate)
      try container.encodeIfPresent(paymentURL, forKey: .paymentURL)
      try container.encodeIfPresent(autopay, forKey: .autopay)
      if let notes {
        if notes.isEmpty {
          try container.encodeNil(forKey: .notes)
        } else {
          try container.encode(notes, forKey: .notes)
        }
      }
    }
  }

  enum CodingKeys: String, CodingKey {
    case recurringTransaction = "recurring_transaction"
  }
}
