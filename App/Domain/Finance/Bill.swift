import Foundation

/// A payment Sure expects to repeat, such as a subscription or a salary.
struct Bill: Equatable, Identifiable, Sendable {
  enum Status: String, Equatable, Sendable {
    /// Sure spotted it; nobody has confirmed it.
    case suggested
    case active
    case paused
    case inactive
    case ended
  }

  enum Kind: String, Equatable, Sendable {
    case bill, subscription, installment, income, transfer, other
  }

  var id: UUID
  var name: String
  /// The usual amount, without a sign.
  var amount: Money
  var status: Status
  var kind: Kind
  /// Money arriving instead of money owed.
  var isIncome: Bool
  var expectedDayOfMonth: Int
  var nextExpectedDate: LocalDate
  /// Once a month on `expectedDayOfMonth`. Other schedules only carry `nextExpectedDate`.
  var isMonthly: Bool
  var autopay = false
  var notes: String?
  var paymentURL: URL?
  var accountID: UUID?
  var accountName: String?
  var merchantID: UUID?
  var merchantName: String?
  /// The smallest and largest a payment has been, in minor units without a sign.
  var amountRange: ClosedRange<Int64>
  var occurrenceCount = 0
}
