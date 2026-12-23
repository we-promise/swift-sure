import Foundation

/// Works out this month's bills from Sure's repeating payments and the
/// transactions around them.
///
/// Sure records when it last matched a payment, but that record can lag the
/// bank feed by weeks. Dates and amounts narrow the search. A payment still
/// needs an unambiguous merchant match across the whole schedule.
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

  /// Index positions by amount once for all bills. Compare in hundredths of
  /// a minor unit so the percentage stays exact.
  private struct Payments {
    typealias Candidate = (index: Int, amount: Int64)
    private let sorted: [Candidate]

    init(_ transactions: [FinanceTransaction]) {
      sorted = transactions.indices.compactMap { index -> Candidate? in
        let (amount, overflow) = transactions[index].amount.minorUnits.multipliedReportingOverflow(by: 100)
        return overflow ? nil : (index, abs(amount))
      }.sorted { $0.amount < $1.amount }
    }

    func candidates(for bill: Bill) -> ArraySlice<Candidate> {
      let (low, lowOverflow) = bill.amountRange.lowerBound.multipliedReportingOverflow(by: 100 - slackPercent)
      let (high, highOverflow) = bill.amountRange.upperBound.multipliedReportingOverflow(by: 100 + slackPercent)
      guard !lowOverflow, !highOverflow else { return [] }
      // Find the first amount at or above the inclusive lower limit.
      var start = 0
      var end = sorted.count
      while start < end {
        let middle = start + (end - start) / 2
        if sorted[middle].amount < low { start = middle + 1 } else { end = middle }
      }
      return sorted[start...].prefix { $0.amount <= high }
    }
  }

  /// This month's standing for every confirmed monthly bill, soonest first.
  /// One transaction pays at most one bill.
  static func statuses(
    bills: [Bill], transactions: [FinanceTransaction], now: Date, calendar: Calendar
  ) -> [BillStatus] {
    let calendar = gregorian(calendar)
    guard let today = try? LocalDate(now, in: calendar) else { return [] }
    let monthly = bills
      .filter { $0.status == .active && $0.isMonthly }
      .sorted { ($0.expectedDayOfMonth, $0.id) < ($1.expectedDayOfMonth, $1.id) }

    guard !monthly.isEmpty else { return [] }
    let payments = Payments(transactions)
    var matcher = BillPaymentMatcher(transactions)

    // A clock change can move local noon. Whole-day counts through a third
    // date need not add up to the direct count between two dates.
    var noons: [LocalDate: Date] = [:]
    func noon(_ day: LocalDate) -> Date? {
      if let value = noons[day] { return value }
      let value = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
      noons[day] = value
      return value
    }
    var distances: [LocalDate: [LocalDate: Int]] = [:]
    func days(from start: LocalDate, to end: LocalDate) -> Int? {
      if let value = distances[start]?[end] { return value }
      guard let first = noon(start), let second = noon(end) else { return nil }
      let value = calendar.dateComponents([.day], from: first, to: second).day
      distances[start, default: [:]][end] = value
      return value
    }

    var dueDates: [Int: LocalDate] = [:]
    for bill in monthly {
      let day = bill.expectedDayOfMonth
      guard let due = dueDates[day] ?? dueDate(day: day, inMonthOf: now, calendar: calendar) else { continue }
      dueDates[day] = due
      guard bill.kind != .transfer, let group = matcher.register(bill) else { continue }
      for candidate in payments.candidates(for: bill) {
        let transaction = transactions[candidate.index]
        guard bill.accountID == nil || bill.accountID == transaction.accountID,
              (transaction.kind == .income) == bill.isIncome,
              transaction.amount.currency == bill.amount.currency,
              !transaction.detail.isPending, !transaction.detail.isTransfer,
              !transaction.detail.movesBetweenAccounts, !transaction.detail.isSplitParent,
              transaction.date <= today,
              let distance = days(from: due, to: transaction.date),
              (-daysEarly...daysLate).contains(distance) else { continue }
        matcher.consider(candidate.index, for: group, days: distance)
      }
    }

    let matches = matcher.matches()
    var result: [BillStatus] = []
    for bill in monthly {
      guard let due = dueDates[bill.expectedDayOfMonth] else { continue }
      let state: BillStatus.State
      if let payment = matches[bill.id] {
        state = .paid(payment)
      } else {
        let days = days(from: today, to: due) ?? 0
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

  private static func gregorian(_ calendar: Calendar) -> Calendar {
    var result = Calendar(identifier: .gregorian)
    result.timeZone = calendar.timeZone
    return result
  }
}
