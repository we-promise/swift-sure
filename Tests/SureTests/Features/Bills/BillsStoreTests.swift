import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Bills store")
struct BillsStoreTests {
  @Test("Loading sorts bills into standing, other schedules and suggestions")
  func load() async {
    let client = BillsClientFake(bills: [
      BillFixture.bill(1, day: 10), BillFixture.bill(2, isMonthly: false),
      BillFixture.bill(3, "Streamly", cents: 1_599, status: .suggested)
    ])
    let store = makeStore(client, payments: [BillFixture.payment(1, day: 10)])
    await store.load()

    let snapshot = store.snapshot
    #expect(snapshot?.paid.map(\.id) == [BillFixture.id(1)])
    #expect(snapshot?.others.map(\.id) == [BillFixture.id(2)])
    #expect(snapshot?.suggestions.map(\.id) == [BillFixture.id(3)])
  }

  @Test("Tracking a suggestion tells the server and loads the new picture")
  func track() async {
    let suggestion = BillFixture.bill(3, "Streamly", cents: 1_599, status: .suggested)
    let client = BillsClientFake(bills: [suggestion])
    let store = makeStore(client)
    await store.load()

    #expect(await store.setTracked(true, suggestion))
    #expect(client.changes == [BillsClientFake.Change(id: suggestion.id, tracked: true)])
    #expect(store.snapshot?.suggestions.isEmpty == true)
    #expect(store.snapshot?.statuses.map(\.id) == [suggestion.id])
    #expect(store.changing.isEmpty)
  }

  @Test("A bill added by hand is sent with its current cycle and joins the list")
  func add() async {
    let client = BillsClientFake(bills: [])
    let store = makeStore(client)
    let amount = Money(minorUnits: 4_200, currency: BillFixture.usd)

    #expect(await store.add(name: "Gym", amount: amount, dayOfMonth: 20, accountID: BillFixture.account, autopay: true) == nil)
    let draft = client.created.first
    #expect(draft?.lastOccurrenceDate.iso8601String == "2026-07-20")
    #expect(draft?.nextExpectedDate.iso8601String == "2026-08-20")
    #expect(store.snapshot?.unpaid.map(\.bill.name) == ["Gym"])

    client.changeFailure = SureAPIError.validation
    #expect(await store.add(name: "Gym", amount: amount, dayOfMonth: 20, accountID: BillFixture.account, autopay: true) != nil)
    #expect(client.created.count == 1)
  }

  @Test("A refused change says why and leaves the bills as they were")
  func refused() async {
    let bill = BillFixture.bill(1)
    let client = BillsClientFake(bills: [bill])
    client.changeFailure = SureAPIError.forbidden
    let store = makeStore(client)
    await store.load()

    #expect(await store.setTracked(false, bill) == false)
    #expect(store.actionError?.isEmpty == false)
    #expect(store.snapshot?.statuses.map(\.id) == [bill.id])
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = BillsClientFake(bills: [BillFixture.bill(1)])
    client.loadFailure = DataFailure.server
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .failed(DataFailure.server.localizedDescription))

    client.loadFailure = nil
    await store.load()
    client.loadFailure = DataFailure.offline
    await store.load()
    #expect(store.snapshot?.statuses.count == 1)

    store.reset()
    #expect(store.state == .idle)
  }

  private func makeStore(_ client: BillsClientFake, payments: [FinanceTransaction] = []) -> BillsStore {
    BillsStore(
      client: client, history: PaymentsFake(payments: payments),
      calendar: BillFixture.calendar, now: { BillFixture.now }
    )
  }
}

@MainActor
private final class BillsClientFake: BillsClient {
  struct Change: Equatable {
    var id: UUID
    var tracked: Bool
  }

  var bills: [Bill]
  var changes: [Change] = []
  var loadFailure: (any Error)?
  var changeFailure: (any Error)?

  init(bills: [Bill]) { self.bills = bills }

  func fetchBills() async throws -> [Bill] {
    if let loadFailure { throw loadFailure }
    return bills
  }

  var created: [BillDraft] = []

  func createBill(_ draft: BillDraft) async throws -> Bill {
    if let changeFailure { throw changeFailure }
    created.append(draft)
    let bill = BillFixture.bill(100 + created.count, draft.name, cents: draft.amount.minorUnits, day: draft.dayOfMonth)
    bills.append(bill)
    return bill
  }

  func setBill(id: UUID, tracked: Bool) async throws {
    if let changeFailure { throw changeFailure }
    changes.append(Change(id: id, tracked: tracked))
    for index in bills.indices where bills[index].id == id {
      bills[index].status = tracked ? .active : .inactive
    }
  }
}

private struct PaymentsFake: TransactionHistoryClient {
  var payments: [FinanceTransaction]
  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] { payments }
}
