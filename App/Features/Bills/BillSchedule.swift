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
    var used: Set<UUID> = []
    var result: [BillStatus] = []
    let monthly = bills
      .filter { $0.status == .active && $0.isMonthly }
      .sorted { ($0.expectedDayOfMonth, $0.id) < ($1.expectedDayOfMonth, $1.id) }

    guard !monthly.isEmpty else { return [] }
    let payments = Payments(transactions)

    // Each date occurs on many payments. Count calendar days once per date,
    // including across month boundaries and daylight saving changes.
    var offsets: [LocalDate: Int] = [today: 0]
    func offset(_ date: LocalDate) -> Int? {
      if let value = offsets[date] { return value }
      let value = days(from: today, to: date, calendar: calendar)
      offsets[date] = value
      return value
    }

    var dueDates: [Int: LocalDate] = [:]
    for bill in monthly {
      let day = bill.expectedDayOfMonth
      guard let due = dueDates[day] ?? dueDate(day: day, inMonthOf: now, calendar: calendar) else { continue }
      dueDates[day] = due
      let dueOffset = offset(due)
      var best: (distance: Int, id: UUID, index: Int)?
      if let dueOffset {
        for candidate in payments.candidates(for: bill) {
          let transaction = transactions[candidate.index]
          guard bill.accountID == nil || bill.accountID == transaction.accountID,
                (transaction.kind == .income) == bill.isIncome,
                transaction.amount.currency == bill.amount.currency,
                !used.contains(transaction.id), let day = offset(transaction.date) else { continue }
          let distance = day - dueOffset
          guard (-daysEarly...daysLate).contains(distance) else { continue }
          let rank = (abs(distance), transaction.id, candidate.index)
          if let best, best <= rank { continue }
          best = rank
        }
      }

      let state: BillStatus.State
      if let best {
        used.insert(best.id)
        state = .paid(transactions[best.index])
      } else {
        let days = dueOffset ?? 0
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
