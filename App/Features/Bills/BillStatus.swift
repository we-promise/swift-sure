import Foundation

extension Bill {
  func paymentLink(for status: BillStatus?) -> URL? {
    status?.isPaid == true ? nil : paymentURL
  }
}

/// Where one bill stands in the current month.
struct BillStatus: Equatable, Identifiable {
  enum State: Equatable {
    /// A matching payment has shown up in the account.
    case paid(FinanceTransaction)
    /// Still to come. Zero days away means today.
    case due(daysAway: Int)
    /// The day has passed and no matching payment has been seen.
    case late(daysAgo: Int)
  }

  var bill: Bill
  /// The day it falls on this month.
  var dueDate: LocalDate
  var state: State

  var id: UUID { bill.id }

  var isPaid: Bool {
    if case .paid = state { return true }
    return false
  }

  var isLate: Bool {
    if case .late = state { return true }
    return false
  }

  /// What it costs this month: the real payment once made, else the usual amount.
  var amount: Money {
    if case .paid(let payment) = state { return payment.amount }
    return bill.amount
  }

  /// "Paid Nov 5", "Due today", "Due in 3 days" or "Not seen yet, due Nov 20".
  var line: String {
    let income = bill.isIncome
    switch state {
    case .paid(let payment):
      let day = FinanceFormatters.monthAndDay(payment.date)
      return income ? String(localized: "Arrived \(day)") : String(localized: "Paid \(day)")
    case .due(0):
      return income ? String(localized: "Expected today") : String(localized: "Due today")
    case .due(1):
      return income ? String(localized: "Expected tomorrow") : String(localized: "Due tomorrow")
    case .due(let days):
      return income ? String(localized: "Expected in \(days) days") : String(localized: "Due in \(days) days")
    case .late:
      let day = FinanceFormatters.monthAndDay(dueDate)
      return income ? String(localized: "Not seen yet, expected \(day)") : String(localized: "Not seen yet, due \(day)")
    }
  }
}
