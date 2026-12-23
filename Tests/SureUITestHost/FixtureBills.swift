import SwiftUI

struct FixtureBills: View {
  @State private var store: BillsStore

  init(paid: Bool) {
    let client = BillPayments(paid: paid)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    _store = State(initialValue: BillsStore(client: client, history: client,
      calendar: calendar, now: { Date(timeIntervalSince1970: 1_786_795_200) }))
  }

  var body: some View {
    NavigationStack {
      BillsView(hasSyncAccess: true)
    }
    .environment(\.billsStore, store)
  }
}

private struct BillPayments: BillsClient, TransactionHistoryClient {
  let paid: Bool
  let account = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  let amount = Money(minorUnits: 10_000, currency: CurrencyCode("USD")!)

  func fetchBills() async throws -> [Bill] {
    [Bill(id: UUID(uuidString: "00000000-0000-4000-8000-000000000401")!, name: "Insurance",
      amount: amount, status: .active, kind: .bill, isIncome: false, expectedDayOfMonth: 10,
      nextExpectedDate: try LocalDate(year: 2026, month: 8, day: 10), isMonthly: true,
      paymentURL: URL(string: "https://biller.example/pay"), accountID: account, accountName: "Checking",
      amountRange: 10_000...10_000)]
  }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    [FinanceTransaction(id: UUID(uuidString: "00000000-0000-4000-8000-000000000301")!,
      merchant: paid ? "Insurance" : "Supermarket", category: paid ? "Bills" : "Groceries", symbol: "cart",
      date: try LocalDate(year: 2026, month: 8, day: 10), amount: amount, kind: .expense,
      accountID: account, detail: TransactionDetail(source: .sure))]
  }

  func createBill(_ draft: BillDraft) async throws -> Bill { throw DataFailure.unavailable }
  func updateBill(id: UUID, _ changes: BillChanges) async throws -> Bill { throw DataFailure.unavailable }
  func setBill(id: UUID, tracked: Bool) async throws { throw DataFailure.unavailable }
  func deleteBill(id: UUID) async throws { throw DataFailure.unavailable }
}
