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

  @Test("Only an active monthly bill needs a transaction history request")
  func historyDemand() async {
    let client = BillsClientFake(bills: [
      BillFixture.bill(1, isMonthly: false), BillFixture.bill(2, status: .suggested)
    ])
    let history = PaymentsFake(payments: [])
    let store = BillsStore(client: client, history: history, calendar: BillFixture.calendar, now: { BillFixture.now })
    await store.load()
    #expect(history.reads == 0)
    #expect(store.snapshot?.others.count == 1)
    client.bills.append(BillFixture.bill(3))
    await store.load()
    #expect(history.reads == 1)
  }

  @Test("An edit that returns the first monthly bill fetches its payments without reloading bills")
  func firstMonthlyEdit() async {
    let bill = BillFixture.bill(1, isMonthly: false)
    let client = BillsClientFake(bills: [bill])
    let payment = BillFixture.payment(1, day: 10)
    let history = PaymentsFake(payments: [payment])
    let store = BillsStore(client: client, history: history, calendar: BillFixture.calendar, now: { BillFixture.now })
    await store.load()
    #expect(history.reads == 0)

    // The schedule changed on the server while the editor was open.
    client.bills[0] = BillFixture.bill(1)
    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "Paid", paymentLink: "") == nil)
    #expect(store.status(bill.id)?.state == .paid(payment))
    #expect(store.bill(bill.id)?.notes == "Paid")
    #expect(history.reads == 1)
    #expect(client.loads == 1)
  }

  @Test("A completed empty payment history needs no second read after an edit")
  func editWithEmptyHistory() async {
    let bill = BillFixture.bill(1)
    let client = BillsClientFake(bills: [bill])
    let history = PaymentsFake(payments: [])
    let store = BillsStore(client: client, history: history, calendar: BillFixture.calendar, now: { BillFixture.now })
    await store.load()
    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "Rent", paymentLink: "") == nil)
    #expect(store.status(bill.id)?.isPaid == false)
    #expect(history.reads == 1)
  }

  @Test("A payment failure after a successful edit keeps the edit without claiming the bill is unpaid")
  func editWithoutPayments() async {
    let bill = BillFixture.bill(1, isMonthly: false)
    let client = BillsClientFake(bills: [bill])
    let history = PaymentsFake(payments: [BillFixture.payment(1, day: 10)])
    let store = BillsStore(client: client, history: history, calendar: BillFixture.calendar, now: { BillFixture.now })
    await store.load()
    client.bills[0] = BillFixture.bill(1)
    history.failure = .offline
    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "Saved", paymentLink: "") == nil)
    #expect(store.bill(bill.id)?.notes == "Saved")
    #expect(store.state == .failed(DataFailure.offline.localizedDescription))
    history.failure = nil
    await store.load()
    #expect(store.status(bill.id)?.isPaid == true)
    #expect(client.updates.count == 1)
  }

  @Test("A payment response after a reset cannot restore an edited bill")
  func resetDuringEdit() async {
    let bill = BillFixture.bill(1, isMonthly: false)
    let client = BillsClientFake(bills: [bill])
    let history = PaymentsFake(payments: [BillFixture.payment(1, day: 10)])
    let store = BillsStore(client: client, history: history, calendar: BillFixture.calendar, now: { BillFixture.now })
    await store.load()
    client.bills[0] = BillFixture.bill(1)
    history.beforeResponse = { [weak store] in store?.reset() }
    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "Saved", paymentLink: "") == nil)
    #expect(store.state == .idle)
    #expect(store.bill(bill.id) == nil)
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

  @Test("An edit sends only what changed and redraws the bill in place, without loading again")
  func update() async {
    let bill = BillFixture.bill(1, day: 10)
    let client = BillsClientFake(bills: [bill, BillFixture.bill(2, "Power", day: 20)])
    let store = makeStore(client, payments: [BillFixture.payment(1, day: 10)])
    await store.load()
    let loads = client.loads

    #expect(await store.update(bill, dayOfMonth: 25, autopay: true, notes: " Shared with Sam ", paymentLink: "rent.example") == nil)
    #expect(client.updates.count == 1)
    let changes = client.updates.first?.changes
    #expect(changes?.dayOfMonth == 25)
    // On 15 August the 25th is still to come this month.
    #expect(changes?.nextExpectedDate?.iso8601String == "2026-08-25")
    #expect(changes?.autopay == true)
    #expect(changes?.notes == "Shared with Sam")
    #expect(changes?.paymentLink == "rent.example")
    #expect(client.loads == loads)

    // Sure's answer takes the bill's place, and its standing follows the new day.
    #expect(store.bill(bill.id)?.expectedDayOfMonth == 25)
    #expect(store.bill(bill.id)?.notes == "Shared with Sam")
    #expect(store.status(bill.id)?.dueDate.iso8601String == "2026-08-25")
    #expect(store.status(bill.id)?.isPaid == false)
    #expect(store.snapshot?.statuses.map(\.id) == [BillFixture.id(2), bill.id])
  }

  @Test("An edit that changes nothing sends nothing; a kept day sends no dates")
  func updateOnlyWhatChanged() async {
    var bill = BillFixture.bill(1, day: 10)
    bill.notes = "Old"
    bill.paymentURL = URL(string: "https://rent.example/pay")
    let client = BillsClientFake(bills: [bill])
    let store = makeStore(client)
    await store.load()

    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "Old", paymentLink: "https://rent.example/pay") == nil)
    #expect(client.updates.isEmpty)

    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "", paymentLink: "") == nil)
    #expect(client.updates.first?.changes == BillChanges(notes: "", paymentLink: ""))
    #expect(store.bill(bill.id)?.notes == nil)
    #expect(store.bill(bill.id)?.paymentURL == nil)
  }

  @Test("The day of a bill on another schedule is never sent")
  func updateNotMonthly() async {
    let bill = BillFixture.bill(2, isMonthly: false)
    let client = BillsClientFake(bills: [bill])
    let store = makeStore(client)
    await store.load()

    #expect(await store.update(bill, dayOfMonth: 3, autopay: true, notes: "", paymentLink: "") == nil)
    #expect(client.updates.first?.changes == BillChanges(autopay: true))
  }

  @Test("A refused edit says why and leaves the bill as it was")
  func updateRefused() async {
    let bill = BillFixture.bill(1)
    let client = BillsClientFake(bills: [bill])
    let store = makeStore(client)
    await store.load()

    client.changeFailure = SureAPIError.validation
    #expect(await store.update(bill, dayOfMonth: 10, autopay: false, notes: "", paymentLink: "ftp://x")
      == "Sure did not accept that. Check the payment link.")
    client.changeFailure = SureAPIError.forbidden
    #expect(await store.update(bill, dayOfMonth: 12, autopay: false, notes: "", paymentLink: "")
      == TransactionEditingFailure(SureAPIError.forbidden).message)
    #expect(store.bill(bill.id) == bill)
    #expect(store.snapshot?.statuses.map(\.bill) == [bill])
  }

  @Test("Deleting tells the server, then takes the bill out of the lists without loading again")
  func delete() async {
    let bill = BillFixture.bill(1)
    let other = BillFixture.bill(2, "Power", day: 20)
    let client = BillsClientFake(bills: [bill, other])
    let store = makeStore(client)
    await store.load()
    let loads = client.loads

    #expect(await store.delete(bill))
    #expect(client.deleted == [bill.id])
    #expect(client.loads == loads)
    #expect(store.bill(bill.id) == nil)
    #expect(store.snapshot?.statuses.map(\.id) == [other.id])
    #expect(store.changing.isEmpty)
    #expect(store.actionError == nil)
  }

  @Test("A refused delete says why and keeps the bill")
  func deleteRefused() async {
    let bill = BillFixture.bill(1)
    let client = BillsClientFake(bills: [bill])
    client.changeFailure = SureAPIError.forbidden
    let store = makeStore(client)
    await store.load()

    #expect(await store.delete(bill) == false)
    #expect(client.deleted.isEmpty)
    #expect(store.actionError == TransactionEditingFailure(SureAPIError.forbidden).message)
    #expect(store.snapshot?.statuses.map(\.id) == [bill.id])
    #expect(store.changing.isEmpty)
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

  var loads = 0

  func fetchBills() async throws -> [Bill] {
    loads += 1
    if let loadFailure { throw loadFailure }
    return bills
  }

  struct Update: Equatable {
    var id: UUID
    var changes: BillChanges
  }

  var updates: [Update] = []
  var deleted: [UUID] = []

  /// Answers as Sure does: the bill with the changes applied.
  func updateBill(id: UUID, _ changes: BillChanges) async throws -> Bill {
    if let changeFailure { throw changeFailure }
    updates.append(Update(id: id, changes: changes))
    guard let index = bills.firstIndex(where: { $0.id == id }) else { throw SureAPIError.notFound }
    if let day = changes.dayOfMonth { bills[index].expectedDayOfMonth = day }
    if let next = changes.nextExpectedDate { bills[index].nextExpectedDate = next }
    if let autopay = changes.autopay { bills[index].autopay = autopay }
    if let notes = changes.notes { bills[index].notes = notes.isEmpty ? nil : notes }
    if let link = changes.paymentLink {
      bills[index].paymentURL = link.isEmpty ? nil : URL(string: link.contains("://") ? link : "https://\(link)")
    }
    return bills[index]
  }

  func deleteBill(id: UUID) async throws {
    if let changeFailure { throw changeFailure }
    deleted.append(id)
    bills.removeAll { $0.id == id }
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

@MainActor
private final class PaymentsFake: TransactionHistoryClient {
  let payments: [FinanceTransaction]
  var failure: DataFailure?
  var beforeResponse: () -> Void = {}
  var reads = 0
  init(payments: [FinanceTransaction]) { self.payments = payments }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    reads += 1
    beforeResponse()
    if let failure { throw failure }
    return payments
  }
}
