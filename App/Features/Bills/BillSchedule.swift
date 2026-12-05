import Foundation

/// Works out this month's bills from Sure's repeating payments and the
/// transactions around them.
///
/// Sure records when it last matched a payment, but that record can lag the
/// bank feed by weeks. So the app looks for the payment itself: same account,
/// about the usual amount, near the usual day.
enum BillSchedule {
  /// How many days before and after the usual day a payment still counts.
  static let daysEarly = 7
  static let daysLate = 10
  /// How far outside the usual range an amount may be, in percent.
  static let slackPercent: Int64 = 5

  /// The transactions a payment of this month's bills could be among: from a
  /// week before the month began up to today.
  static func window(now: Date, calendar: Calendar) -> TransactionDateWindow? {
    let calendar = gregorian(calendar)
    guard let month = calendar.dateInterval(of: .month, for: now),
          let start = calendar.date(byAdding: .day, value: -daysEarly, to: month.start),
          let first = try? LocalDate(start, in: calendar),
          let today = try? LocalDate(now, in: calendar) else { return nil }
    return try? TransactionDateWindow(startDate: first, endDate: today)
  }

  /// The day a monthly bill falls on in the month of `now`. A bill set for the
  /// 31st falls on the last day of a shorter month.
  static func dueDate(day: Int, inMonthOf now: Date, calendar: Calendar) -> LocalDate? {
    let calendar = gregorian(calendar)
    guard let length = calendar.range(of: .day, in: .month, for: now)?.count else { return nil }
    let parts = calendar.dateComponents([.year, .month], from: now)
    guard let year = parts.year, let month = parts.month else { return nil }
    return try? LocalDate(year: year, month: month, day: min(max(day, 1), length))
  }

  /// True when `transaction` could be a payment of `bill`, leaving the date aside.
  static func fits(_ transaction: FinanceTransaction, _ bill: Bill) -> Bool {
    if let account = bill.accountID, transaction.accountID != account { return false }
    guard (transaction.kind == .income) == bill.isIncome,
          transaction.amount.currency == bill.amount.currency else { return false }
    let cents = abs(transaction.amount.minorUnits)
    // Whole-number percent keeps money out of floating point.
    let (low, lowOverflow) = bill.amountRange.lowerBound.multipliedReportingOverflow(by: 100 - slackPercent)
    let (high, highOverflow) = bill.amountRange.upperBound.multipliedReportingOverflow(by: 100 + slackPercent)
    let (scaled, overflow) = cents.multipliedReportingOverflow(by: 100)
    guard !lowOverflow, !highOverflow, !overflow else { return false }
    return (low...high).contains(scaled)
  }

  /// This month's standing for every confirmed monthly bill, soonest first.
  /// One transaction pays at most one bill.
  static func statuses(
    bills: [Bill], transactions: [FinanceTransaction], now: Date, calendar: Calendar
  ) -> [BillStatus] {
    let calendar = gregorian(calendar)
    guard let today = try? LocalDate(now, in: calendar) else { return [] }
    var used: Set<UUID> = []
    var result: [BillStatus] = []
    let monthly = bills
      .filter { $0.status == .active && $0.isMonthly }
      .sorted { ($0.expectedDayOfMonth, $0.id.uuidString) < ($1.expectedDayOfMonth, $1.id.uuidString) }

    for bill in monthly {
      guard let due = dueDate(day: bill.expectedDayOfMonth, inMonthOf: now, calendar: calendar) else { continue }
      let payment = transactions
        .filter { !used.contains($0.id) && fits($0, bill) }
        .compactMap { transaction -> (FinanceTransaction, Int)? in
          guard let days = days(from: due, to: transaction.date, calendar: calendar),
                (-daysEarly...daysLate).contains(days) else { return nil }
          return (transaction, abs(days))
        }
        .min { ($0.1, $0.0.id.uuidString) < ($1.1, $1.0.id.uuidString) }?
        .0

      let state: BillStatus.State
      if let payment {
        used.insert(payment.id)
        state = .paid(payment)
      } else {
        let days = days(from: today, to: due, calendar: calendar) ?? 0
        state = days >= 0 ? .due(daysAway: days) : .late(daysAgo: -days)
      }
      result.append(BillStatus(bill: bill, dueDate: due, state: state))
    }
    return result
  }

  /// The cycle a new bill is in: the next time its day comes round, today
  /// included, and the time before that.
  static func cycle(day: Int, now: Date, calendar: Calendar) -> (last: LocalDate, next: LocalDate)? {
    let calendar = gregorian(calendar)
    guard let today = try? LocalDate(now, in: calendar),
          let month = calendar.dateInterval(of: .month, for: now)?.start,
          let following = calendar.date(byAdding: .month, value: 1, to: month),
          let preceding = calendar.date(byAdding: .month, value: -1, to: month),
          let thisMonth = dueDate(day: day, inMonthOf: month, calendar: calendar),
          let nextMonth = dueDate(day: day, inMonthOf: following, calendar: calendar),
          let lastMonth = dueDate(day: day, inMonthOf: preceding, calendar: calendar) else { return nil }
    return thisMonth >= today ? (lastMonth, thisMonth) : (thisMonth, nextMonth)
  }

  /// Suggestions worth showing: one of each, and none that repeat a confirmed
  /// bill. Sure often suggests the same payment twice, once by name and once
  /// by merchant.
  static func suggestions(from bills: [Bill]) -> [Bill] {
    func key(_ bill: Bill) -> String {
      "\(bill.accountID?.uuidString ?? "")|\(bill.amount.minorUnits)|\(bill.amount.currency.rawValue)|\(bill.expectedDayOfMonth)"
    }
    var seen = Set(bills.filter { $0.status == .active }.map(key))
    return bills
      .filter { $0.status == .suggested }
      .sorted { ($0.expectedDayOfMonth, $0.name, $0.id.uuidString) < ($1.expectedDayOfMonth, $1.name, $1.id.uuidString) }
      .filter { seen.insert(key($0)).inserted }
  }

  private static func days(from start: LocalDate, to end: LocalDate, calendar: Calendar) -> Int? {
    guard let first = date(start, calendar), let second = date(end, calendar) else { return nil }
    return calendar.dateComponents([.day], from: first, to: second).day
  }

  private static func date(_ day: LocalDate, _ calendar: Calendar) -> Date? {
    calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
  }

  private static func gregorian(_ calendar: Calendar) -> Calendar {
    var result = Calendar(identifier: .gregorian)
    result.timeZone = calendar.timeZone
    return result
  }
}
