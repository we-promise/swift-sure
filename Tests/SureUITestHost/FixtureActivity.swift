import Foundation

/// A month of made-up transactions for the Activity screen.
enum FixtureActivity {
  static let transactions: [FinanceTransaction] = [
    make(1, "Blue Bottle Coffee", "Food & Drink", "cup.and.saucer", day: 15, cents: 650,
      detail: TransactionDetail(source: .sure, accountName: "Sure Checking", notes: "With Sam",
        tags: ["Work"])),
    make(2, "Whole Foods", "Groceries", "cart", day: 15, cents: 8_412),
    make(3, "Payroll", "Income", "banknote", day: 14, cents: 320_000, kind: .income),
    make(4, "Shell", "Transport", "fuelpump", day: 13, cents: 4_780),
    make(5, "Netflix", "Subscriptions", "play.rectangle", day: 12, cents: 1_549),
    make(6, "Philz Coffee", "Food & Drink", "cup.and.saucer", day: 12, cents: 575),
    make(7, "Interest", "Income", "percent", day: 10, cents: 312, kind: .income),
    make(8, "Pharmacy", "Health", "cross.case", day: 9, cents: 2_299),
    make(9, "Blue Bottle Coffee", "Food & Drink", "cup.and.saucer", day: 8, cents: 925)
  ]

  /// Together with the original coffee purchase, 18 charges match the same receipt.
  static let repeatedPurchases: [FinanceTransaction] = (1...17).map { index in
    let credit = index % 2 == 1
    var charge = make(9 + index, "Blue Bottle Coffee", "Food & Drink", "cup.and.saucer",
      day: 15 - index / 2, cents: 650,
      detail: TransactionDetail(source: .sure, accountName: credit ? "Visa Platinum" : "Sure Checking"))
    if credit { charge.accountID = UUID(uuidString: "00000000-0000-0000-0000-000000000003")! }
    return charge
  }

  // swiftlint:disable:next function_parameter_count
  private static func make(
    _ number: Int, _ merchant: String, _ category: String, _ symbol: String,
    day: Int, cents: Int, kind: TransactionKind = .expense, detail: TransactionDetail = TransactionDetail()
  ) -> FinanceTransaction {
    FinanceTransaction(
      id: UUID(uuidString: "00000000-0000-4000-8000-0000000007\(String(format: "%02d", number))")!,
      merchant: merchant, category: category, symbol: symbol,
      // swiftlint:disable:next force_try
      date: try! LocalDate(year: 2024, month: 2, day: day),
      amount: Money(minorUnits: Int64(cents), currency: CurrencyCode("USD")!), kind: kind,
      accountID: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, detail: detail
    )
  }
}
