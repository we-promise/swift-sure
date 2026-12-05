import Foundation
@testable import Sure

enum BillFixture {
  static let usd = CurrencyCode("USD")!
  static let account = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  static var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }
  /// 15 August 2026, midday UTC.
  static let now = Date(timeIntervalSince1970: 1_786_795_200)

  static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  static func bill(
    _ number: Int, _ name: String = "Rent", cents: Int64 = 10_000, day: Int = 10,
    status: Bill.Status = .active, isIncome: Bool = false, isMonthly: Bool = true,
    range: ClosedRange<Int64>? = nil
  ) -> Bill {
    Bill(
      id: id(number), name: name, amount: Money(minorUnits: cents, currency: usd), status: status,
      kind: isIncome ? .income : .bill, isIncome: isIncome, expectedDayOfMonth: day,
      nextExpectedDate: try! LocalDate(year: 2026, month: 9, day: min(day, 28)), isMonthly: isMonthly,
      accountID: account, amountRange: range ?? cents...cents
    )
  }

  static func payment(_ number: Int, cents: Int64 = 10_000, day: Int, month: Int = 8, income: Bool = false) -> FinanceTransaction {
    FinanceTransaction(
      id: id(1_000 + number), merchant: "Payment", category: "Bills", symbol: "creditcard.fill",
      date: try! LocalDate(year: 2026, month: month, day: day),
      amount: Money(minorUnits: cents, currency: usd), kind: income ? .income : .expense,
      accountID: account, detail: TransactionDetail(source: .sure)
    )
  }
}
