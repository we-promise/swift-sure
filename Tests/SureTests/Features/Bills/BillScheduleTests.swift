import Foundation
import Testing
@testable import Sure

@Suite("Bill schedule")
struct BillScheduleTests {
  private let calendar = BillFixture.calendar
  private let now = BillFixture.now

  private func statuses(_ bills: [Bill], _ transactions: [FinanceTransaction]) -> [BillStatus] {
    BillSchedule.statuses(bills: bills, transactions: transactions, now: now, calendar: calendar)
  }

  @Test("A payment near the day, in the account, for about the amount marks the bill paid")
  func paid() {
    let bill = BillFixture.bill(1, day: 10, range: 9_500...10_500)
    let result = statuses([bill], [BillFixture.payment(1, cents: 10_900, day: 12)])
    #expect(result.first?.isPaid == true)
    #expect(result.first?.amount.minorUnits == 10_900)
  }

  @Test("Too far from the amount or the day is not a payment")
  func notPaid() {
    let bill = BillFixture.bill(1, day: 10)
    #expect(statuses([bill], [BillFixture.payment(1, cents: 10_600, day: 10)]).first?.state == .late(daysAgo: 5))
    #expect(statuses([bill], [BillFixture.payment(1, day: 2, month: 8)]).first?.state == .late(daysAgo: 5))
    #expect(statuses([bill], [BillFixture.payment(1, day: 10, income: true)]).first?.isPaid == false)
  }

  @Test("One transaction pays one bill, and unpaid bills count the days")
  func oneEach() {
    let bills = [BillFixture.bill(1, day: 10), BillFixture.bill(2, day: 11), BillFixture.bill(3, day: 20)]
    let result = statuses(bills, [BillFixture.payment(1, day: 10)])
    #expect(result.map(\.isPaid) == [true, false, false])
    #expect(result[1].state == .late(daysAgo: 4))
    #expect(result[2].state == .due(daysAway: 5))
  }

  @Test("Only confirmed monthly bills get a standing")
  func onlyActiveMonthly() {
    let bills = [
      BillFixture.bill(1, status: .suggested), BillFixture.bill(2, status: .inactive),
      BillFixture.bill(3, isMonthly: false), BillFixture.bill(4)
    ]
    #expect(statuses(bills, []).map(\.id) == [BillFixture.id(4)])
  }

  @Test("The 31st falls on the last day of a shorter month")
  func clampedDay() throws {
    let february = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 10)))
    #expect(BillSchedule.dueDate(day: 31, inMonthOf: february, calendar: calendar)?.iso8601String == "2026-02-28")
  }

  @Test("The window runs from a week before the month to today")
  func window() {
    let window = BillSchedule.window(now: now, calendar: calendar)
    #expect(window?.startDate.iso8601String == "2026-07-25")
    #expect(window?.endDate.iso8601String == "2026-08-15")
  }

  @Test("A new bill's cycle ends on the next time its day comes round")
  func cycle() {
    // Today is 15 August 2026.
    let passed = BillSchedule.cycle(day: 5, now: now, calendar: calendar)
    #expect(passed?.last.iso8601String == "2026-08-05")
    #expect(passed?.next.iso8601String == "2026-09-05")
    let today = BillSchedule.cycle(day: 15, now: now, calendar: calendar)
    #expect(today?.next.iso8601String == "2026-08-15")
    let monthEnd = BillSchedule.cycle(day: 31, now: now, calendar: calendar)
    #expect(monthEnd?.last.iso8601String == "2026-07-31")
    #expect(monthEnd?.next.iso8601String == "2026-08-31")
  }

  @Test("Suggestions drop repeats of each other and of confirmed bills")
  func suggestions() {
    let bills = [
      BillFixture.bill(1, "Gym", cents: 3_000, day: 3),
      BillFixture.bill(2, "Gym", cents: 3_000, day: 3, status: .suggested),
      BillFixture.bill(3, "Streamly", cents: 1_599, day: 5, status: .suggested),
      BillFixture.bill(4, "STREAMLY INC", cents: 1_599, day: 5, status: .suggested)
    ]
    #expect(BillSchedule.suggestions(from: bills).map(\.id) == [BillFixture.id(4)])
  }

  @Test("Totals never add different currencies together")
  func totals() {
    var euro = BillFixture.bill(3, cents: 500)
    euro.amount = Money(minorUnits: 500, currency: CurrencyCode("EUR")!)
    let list = [BillFixture.bill(1), BillFixture.bill(2), euro].map {
      BillStatus(bill: $0, dueDate: try! LocalDate(year: 2026, month: 8, day: 10), state: .due(daysAway: 1))
    }
    let total = BillsStore.Snapshot.total(list)
    #expect(total?.contains(" + ") == true)
    #expect(total?.hasPrefix(FinanceFormatters.currency(Money(minorUnits: 20_000, currency: BillFixture.usd))) == true)
    #expect(BillsStore.Snapshot.total([]) == nil)
  }
}
