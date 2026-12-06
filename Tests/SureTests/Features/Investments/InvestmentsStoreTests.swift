import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Investments store")
struct InvestmentsStoreTests {
  @Test("Loading groups holdings by account, keeping each account's latest day")
  func load() async {
    let client = InvestmentsClientFake()
    client.holdings = [
      InvestmentFixture.holding(1, "ZED", day: 14), InvestmentFixture.holding(2, "ACME", day: 14),
      InvestmentFixture.holding(3, "SOLD", day: 13),
      InvestmentFixture.holding(4, "BOND", account: InvestmentFixture.pension, accountName: "Annuity", day: 12)
    ]
    client.trades = [InvestmentFixture.trade(1)]
    let store = makeStore(client)
    #expect(store.state == .idle)
    await store.load()

    let groups = store.snapshot?.groups
    #expect(groups?.map(\.accountName) == ["Annuity", "Brokerage"])
    #expect(groups?.last?.holdings.map(\.ticker) == ["ACME", "ZED"])
    #expect(groups?.last?.date == InvestmentFixture.day(14))
    #expect(groups?.first?.date == InvestmentFixture.day(12))
    #expect(store.snapshot?.trades.map(\.id) == [InvestmentFixture.id(701)])
    // A month of holdings and a year of trades, counted back from the injected day.
    #expect(client.holdingReads == [.init(accountID: nil, start: "2026-07-15")])
    #expect(client.tradeReads == [.init(accountID: nil, start: "2025-08-15")])
  }

  @Test("Nothing held and nothing traded is a loaded, empty picture")
  func empty() async {
    let store = makeStore(InvestmentsClientFake())
    await store.load()
    #expect(store.snapshot?.isEmpty == true)
    #expect(store.state == .loaded(.init(groups: [], trades: [])))
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = InvestmentsClientFake()
    client.holdings = [InvestmentFixture.holding(1)]
    client.loadFailure = DataFailure.server
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .failed(DataFailure.server.localizedDescription))

    client.loadFailure = nil
    await store.load()
    client.loadFailure = DataFailure.offline
    await store.load()
    #expect(store.snapshot?.groups.count == 1)

    store.reset()
    #expect(store.state == .idle)
    #expect(store.securities.isEmpty)
  }

  @Test("A cancelled first load goes back to idle, so it is tried again")
  func cancelled() async {
    let client = InvestmentsClientFake()
    client.loadFailure = CancellationError()
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .idle)
  }

  @Test("A store for one account reads that account alone")
  func scoped() async {
    let client = InvestmentsClientFake()
    client.holdings = [
      InvestmentFixture.holding(1),
      InvestmentFixture.holding(2, account: InvestmentFixture.pension, accountName: "Annuity")
    ]
    let store = makeStore(client).scoped(to: InvestmentFixture.pension)
    await store.load()

    #expect(store.accountID == InvestmentFixture.pension)
    #expect(store.snapshot?.groups.map(\.accountID) == [InvestmentFixture.pension])
    #expect(client.holdingReads.map(\.accountID) == [InvestmentFixture.pension])
    #expect(client.tradeReads.map(\.accountID) == [InvestmentFixture.pension])
    #expect(store.accounts.map(\.id) == [InvestmentFixture.pension])
  }

  @Test("Trades go in investment accounts and in accounts that already hold something")
  func accounts() async {
    let client = InvestmentsClientFake()
    client.holdings = [InvestmentFixture.holding(1, account: InvestmentFixture.id(103), accountName: "Crypto")]
    let store = makeStore(client)
    #expect(store.accounts.map(\.name) == ["Annuity", "Brokerage"])
    await store.load()
    #expect(store.accounts.map(\.name) == ["Annuity", "Brokerage", "Crypto"])
  }

  @Test("A new trade is sent as entered, then the picture is read again")
  func add() async throws {
    let client = InvestmentsClientFake()
    var changed = 0
    let store = makeStore(client) { changed += 1 }
    await store.load()
    let draft = TradeDraft(
      accountID: InvestmentFixture.brokerage, date: InvestmentFixture.day(10), side: .buy,
      quantity: 2, price: 190, security: .ticker("ACME")
    )

    #expect(await store.add(draft) == nil)
    #expect(client.created == [draft])
    #expect(store.snapshot?.trades.count == 1)
    #expect(changed == 1)

    client.changeFailure = SureAPIError.validation
    let refusal = try #require(await store.add(draft))
    #expect(refusal.contains("trade"))
    client.changeFailure = SureAPIError.forbidden
    #expect(await store.add(draft) == TransactionEditingFailure(SureAPIError.forbidden).message)
    #expect(client.created.count == 1)
    #expect(changed == 1)
  }

  @Test("An edit follows the server's answer in place")
  func update() async {
    let client = InvestmentsClientFake()
    client.trades = [InvestmentFixture.trade(1), InvestmentFixture.trade(2)]
    var changed = 0
    let store = makeStore(client) { changed += 1 }
    await store.load()
    let trade = client.trades[0]
    let change = TradeChange(
      date: InvestmentFixture.day(11), notes: "Trim", terms: .init(side: .sell, quantity: 3, price: 191)
    )

    #expect(await store.update(trade, change) == nil)
    #expect(client.changes == [change])
    #expect(store.trade(id: trade.id)?.quantity == -3)
    #expect(store.trade(id: trade.id)?.notes == "Trim")
    #expect(store.trade(id: trade.id)?.date == InvestmentFixture.day(11))
    #expect(store.snapshot?.trades.count == 2)
    #expect(store.changing.isEmpty)
    #expect(changed == 1)
  }

  @Test("A refused edit says why and leaves the trade as it was")
  func updateRefused() async {
    let client = InvestmentsClientFake()
    client.trades = [InvestmentFixture.trade(1)]
    let store = makeStore(client)
    await store.load()
    client.changeFailure = SureAPIError.forbidden

    let message = await store.update(client.trades[0], TradeChange(date: InvestmentFixture.day(11), notes: "", terms: nil))
    #expect(message?.isEmpty == false)
    #expect(store.trade(id: InvestmentFixture.id(701))?.date == InvestmentFixture.day(10))
    #expect(store.changing.isEmpty)
  }

  @Test("Deleting removes the trade once the server has taken it")
  func delete() async {
    let client = InvestmentsClientFake()
    client.trades = [InvestmentFixture.trade(1), InvestmentFixture.trade(2)]
    var changed = 0
    let store = makeStore(client) { changed += 1 }
    await store.load()

    #expect(await store.delete(client.trades[0]))
    #expect(client.deleted == [InvestmentFixture.id(701)])
    #expect(store.snapshot?.trades.map(\.id) == [InvestmentFixture.id(702)])
    #expect(store.trade(id: InvestmentFixture.id(701)) == nil)
    #expect(changed == 1)
  }

  @Test("A refused delete says why and keeps the trade")
  func deleteRefused() async {
    let client = InvestmentsClientFake()
    client.trades = [InvestmentFixture.trade(1)]
    let store = makeStore(client)
    await store.load()
    client.changeFailure = SureAPIError.forbidden

    #expect(await store.delete(client.trades[0]) == false)
    #expect(store.actionError?.isEmpty == false)
    #expect(store.snapshot?.trades.count == 1)
    #expect(store.changing.isEmpty)
  }

  @Test("Securities for the form load when asked; a failure leaves them as they were")
  func securities() async {
    let client = InvestmentsClientFake()
    client.securities = [InvestmentFixture.security()]
    let store = makeStore(client)
    await store.loadSecurities()
    #expect(store.securities.map(\.ticker) == ["ACME"])

    client.securityFailure = DataFailure.offline
    await store.loadSecurities()
    #expect(store.securities.count == 1)
  }

  @Test("A trade's kind comes from Sure's label, else from the sign of its shares")
  func side() {
    var trade = InvestmentFixture.trade(1, quantity: -4)
    #expect(trade.side == .sell)
    #expect(trade.line.hasPrefix("Sell"))
    trade.activityLabel = "Buy"
    #expect(trade.side == .buy)
    trade.activityLabel = "Dividend"
    trade.quantity = 0
    #expect(trade.side == nil)
    #expect(trade.line.hasPrefix("Dividend"))
  }

  @Test("Only a plain number is read as a price")
  func plainDecimal() {
    #expect(PlainDecimal.parse("190.12") == Decimal(string: "190.12"))
    #expect(PlainDecimal.parse("-0.5e1") == -5)
    #expect(PlainDecimal.parse("$190.12") == nil)
    #expect(PlainDecimal.parse("1,900.12") == nil)
    #expect(PlainDecimal.parse("") == nil)
  }

  private func makeStore(_ client: InvestmentsClientFake, didChange: @escaping () -> Void = {}) -> InvestmentsStore {
    InvestmentsStore(
      client: client, calendar: InvestmentFixture.calendar, now: { InvestmentFixture.now },
      accounts: {
        [
          InvestmentFixture.account(InvestmentFixture.brokerage, "Brokerage"),
          InvestmentFixture.account(InvestmentFixture.pension, "Annuity"),
          InvestmentFixture.account(InvestmentFixture.id(103), "Crypto", kind: .cash),
          InvestmentFixture.account(InvestmentFixture.id(104), "Checking", kind: .cash)
        ]
      },
      didChange: didChange
    )
  }
}
