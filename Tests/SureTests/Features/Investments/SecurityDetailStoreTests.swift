import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Security detail store")
struct SecurityDetailStoreTests {
  @Test("Loading reads the security and ninety days of its prices")
  func load() async {
    let client = InvestmentsClientFake()
    client.securities = [InvestmentFixture.security()]
    client.prices = [InvestmentFixture.price(1, day: 11), InvestmentFixture.price(2, day: 12)]
    let store = makeStore(client)
    #expect(store.prices == .loading)
    await store.load()

    #expect(store.security?.ticker == "ACME")
    #expect(store.prices == .loaded(client.prices))
    #expect(client.priceReads == [.init(accountID: InvestmentFixture.acme, start: "2026-05-17")])
  }

  @Test("No prices is a loaded, empty history")
  func empty() async {
    let store = makeStore(InvestmentsClientFake())
    await store.load()
    #expect(store.prices == .loaded([]))
    #expect(store.security == nil)
  }

  @Test("Prices in another currency than the latest are left out, never converted")
  func oneCurrency() async {
    let client = InvestmentsClientFake()
    client.prices = [
      InvestmentFixture.price(1, day: 10, "EUR"), InvestmentFixture.price(2, day: 11), InvestmentFixture.price(3, day: 12)
    ]
    let store = makeStore(client)
    await store.load()
    #expect(store.prices == .loaded(Array(client.prices.dropFirst())))
  }

  @Test("Prices that fail say why; facts that fail are simply absent")
  func failures() async {
    let client = InvestmentsClientFake()
    client.securityFailure = DataFailure.authorization
    client.priceFailure = DataFailure.server
    let store = makeStore(client)
    await store.load()

    #expect(store.security == nil)
    #expect(store.prices == .failed(DataFailure.server.localizedDescription))

    client.priceFailure = CancellationError()
    await store.load()
    #expect(store.prices == .failed(DataFailure.server.localizedDescription))
  }

  private func makeStore(_ client: InvestmentsClientFake) -> SecurityDetailStore {
    SecurityDetailStore(
      client: client, securityID: InvestmentFixture.acme,
      calendar: InvestmentFixture.calendar, now: { InvestmentFixture.now }
    )
  }
}
