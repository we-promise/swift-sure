import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Transfers store")
struct TransfersStoreTests {
  private func side(_ number: Int, _ account: String, cents: Int64, day: Int) -> TransferSide {
    TransferSide(
      transactionID: BillFixture.id(700 + number), name: "Transfer", accountID: BillFixture.id(100 + number),
      accountName: account, date: try! LocalDate(year: 2026, month: 8, day: day),
      signedAmount: Money(minorUnits: cents, currency: BillFixture.usd)
    )
  }

  private func transfer(
    _ number: Int, _ status: MatchedTransfer.Status, day: Int, kind: MatchedTransfer.Kind = .transfer, notes: String? = nil
  ) -> MatchedTransfer {
    MatchedTransfer(
      id: BillFixture.id(900 + number), status: status, kind: kind,
      date: try! LocalDate(year: 2026, month: 8, day: day),
      amount: Money(minorUnits: 25_000, currency: BillFixture.usd), notes: notes,
      inflow: side(2, "Savings", cents: -25_000, day: day), outflow: side(1, "Checking", cents: 25_000, day: day)
    )
  }

  private func rejected(_ number: Int, day: Int) -> RejectedTransfer {
    RejectedTransfer(
      id: BillFixture.id(950 + number),
      inflow: side(2, "Savings", cents: -4_000, day: day), outflow: side(1, "Checking", cents: 4_000, day: day)
    )
  }

  @Test("Loading sorts matched transfers newest first and splits them by status")
  func load() async {
    let client = EnrichmentClientFake()
    client.transfers = [transfer(1, .confirmed, day: 3), transfer(2, .pending, day: 9), transfer(3, .confirmed, day: 12)]
    client.rejected = [rejected(1, day: 2), rejected(2, day: 8)]
    let store = TransfersStore(client: client)
    #expect(store.state == .idle)

    await store.load()
    let snapshot = store.snapshot
    #expect(snapshot?.matched.map(\.id) == [BillFixture.id(903), BillFixture.id(902), BillFixture.id(901)])
    #expect(snapshot?.pending.map(\.id) == [BillFixture.id(902)])
    #expect(snapshot?.confirmed.count == 2)
    #expect(snapshot?.rejected.map(\.id) == [BillFixture.id(952), BillFixture.id(951)])
    #expect(snapshot?.isEmpty == false)
  }

  @Test("A server with no transfers loads an empty picture")
  func empty() async {
    let store = TransfersStore(client: EnrichmentClientFake())
    await store.load()
    #expect(store.snapshot?.isEmpty == true)
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = EnrichmentClientFake()
    client.transfers = [transfer(1, .confirmed, day: 3)]
    client.loadFailure = SureAPIError.forbidden
    let store = TransfersStore(client: client)
    await store.load()
    #expect(store.state == .failed("This sign-in can’t read transfers."))

    client.loadFailure = DataFailure.server
    await store.load()
    #expect(store.state == .failed(DataFailure.server.localizedDescription))

    client.loadFailure = nil
    await store.load()
    client.loadFailure = DataFailure.offline
    await store.load()
    #expect(store.snapshot?.matched.count == 1)

    store.reset()
    #expect(store.state == .idle)
  }

  @Test("A row says where the money went, when, what kind and how much")
  func rows() {
    let loan = TransferRow.Model(transfer(1, .confirmed, day: 3, kind: .loanPayment, notes: "Extra"))
    #expect(loan.from == "Checking")
    #expect(loan.to == "Savings")
    #expect(loan.line.hasSuffix("Loan payment · Extra"))
    #expect(loan.amount == FinanceFormatters.currency(Money(minorUnits: 25_000, currency: BillFixture.usd)))

    let plain = TransferRow.Model(transfer(2, .pending, day: 3))
    #expect(!plain.line.contains("·"))

    let turnedDown = TransferRow.Model(rejected(1, day: 2))
    #expect(turnedDown.line.hasSuffix("· Transfer"))
    #expect(turnedDown.amount == FinanceFormatters.currency(Money(minorUnits: 4_000, currency: BillFixture.usd)))
  }
}
