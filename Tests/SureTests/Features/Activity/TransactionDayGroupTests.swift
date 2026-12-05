import Foundation
import Testing
@testable import Sure

@Suite("Transactions split by day")
struct TransactionDayGroupTests {
  @Test("Transactions are grouped by date in the order they arrive")
  func groups() throws {
    let fourth = try LocalDate(year: 2026, month: 12, day: 4)
    let third = try LocalDate(year: 2026, month: 12, day: 3)
    let coffee = transaction("Coffee", on: fourth)
    let rent = transaction("Rent", on: fourth)
    let pay = transaction("Pay", on: third)

    let groups = TransactionDayGroup.groups(from: [coffee, rent, pay])

    #expect(groups.map(\.date) == [fourth, third])
    #expect(groups.first?.transactions == [coffee, rent])
    #expect(groups.last?.transactions == [pay])
  }

  @Test("A date that comes back later joins its own day instead of starting a second one")
  func outOfOrder() throws {
    let fourth = try LocalDate(year: 2026, month: 12, day: 4)
    let third = try LocalDate(year: 2026, month: 12, day: 3)
    let groups = TransactionDayGroup.groups(from: [
      transaction("A", on: fourth), transaction("B", on: third), transaction("C", on: fourth)
    ])
    #expect(groups.map(\.date) == [fourth, third])
    #expect(groups.first?.transactions.map(\.merchant) == ["A", "C"])
  }

  @Test("No transactions give no days")
  func empty() {
    #expect(TransactionDayGroup.groups(from: []).isEmpty)
  }

  @Test("Money text sets two trailing decimals apart and leaves other amounts whole")
  func moneySplit() {
    #expect(MoneyText.split("$14,824.57") == ("$14,824", ".57"))
    #expect(MoneyText.split("-1.234,50 €").cents.isEmpty)
    #expect(MoneyText.split("1.234,50") == ("1.234", ",50"))
    #expect(MoneyText.split("¥1,200") == ("¥1,200", ""))
    #expect(MoneyText.split("$5") == ("$5", ""))
  }

  private func transaction(_ merchant: String, on date: LocalDate) -> FinanceTransaction {
    FinanceTransaction(
      id: UUID(), merchant: merchant, category: "Food", symbol: "cart", date: date,
      amount: Money(minorUnits: 500, currency: CurrencyCode("USD")!), kind: .expense, accountID: UUID()
    )
  }
}
