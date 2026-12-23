import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Account values store")
struct AccountValuesStoreTests {
  private static let usd = CurrencyCode("USD")!
  private static let accountID = BillFixture.id(101)

  private static func day(_ day: Int, month: Int = 8) -> LocalDate {
    try! LocalDate(year: 2026, month: month, day: day)
  }

  private static func point(_ number: Int, day: Int, cents: Int64) -> AccountBalancePoint {
    AccountBalancePoint(id: BillFixture.id(700 + number), date: Self.day(day), balance: Money(minorUnits: cents, currency: usd))
  }

  private static func valuation(_ number: Int, day: Int, amount: Decimal? = 100) -> AccountValuation {
    AccountValuation(
      id: BillFixture.id(600 + number), accountID: accountID, date: Self.day(day), currency: usd,
      amountText: amount.map { "\($0)" } ?? "$100.00", amount: amount, notes: nil
    )
  }

  private func makeStore(_ client: AccountValuesClientFake, isLiability: Bool = false,
                     didChange: @escaping () -> Void = {}) -> AccountValuesStore {
    AccountValuesStore(
      account: .init(id: Self.accountID, name: "Checking", currency: Self.usd, isLiability: isLiability),
      client: client, calendar: BillFixture.calendar, now: { BillFixture.now }, didChange: didChange
    )
  }

  @Test("Loading shows ghosts, then the balance line and the recorded values")
  func loads() async throws {
    let points = [Self.point(1, day: 1, cents: 10_000), Self.point(2, day: 2, cents: 8_000), Self.point(3, day: 3, cents: 12_500)]
    let values = [Self.valuation(1, day: 3)]
    let client = AccountValuesClientFake(balances: [.success(points)], valuations: [.success(values)])
    let store = makeStore(client)
    var seen: [Bool] = []
    client.beforeBalances = { seen.append(store.balances == .loading) }
    client.beforeValuations = { seen.append(store.valuations == .loading) }
    #expect(store.balances == .idle && store.valuations == .idle)

    await store.load()

    #expect(seen == [true, true])
    #expect(store.balances == .loaded(points))
    #expect(store.valuations == .loaded(values))
    let summary = try #require(store.summary)
    #expect(summary.first == points[0] && summary.latest == points[2])
    #expect(summary.lowest.minorUnits == 8_000 && summary.highest.minorUnits == 12_500)
    #expect(summary.change?.minorUnits == 2_500)
    // The default window is the last 90 days, today included.
    #expect(client.balanceRequests == [AccountBalanceRequest(
      accountID: Self.accountID, currency: Self.usd, startDate: Self.day(18, month: 5), endDate: Self.day(15)
    )])
    #expect(client.valuationAccounts == [Self.accountID])
  }

  @Test("What is owed reads below zero, turned once")
  func liabilitySign() async {
    let client = AccountValuesClientFake(
      balances: [.success([Self.point(1, day: 1, cents: 50_000), Self.point(2, day: 2, cents: -1_000)])],
      valuations: [.success([])]
    )
    let store = makeStore(client, isLiability: true)
    await store.load()
    #expect(store.balances == .loaded([Self.point(1, day: 1, cents: -50_000), Self.point(2, day: 2, cents: 1_000)]))
    #expect(store.summary?.change?.minorUnits == 51_000)
  }

  @Test("Nothing recorded and no history are empty, not failures")
  func empty() async {
    let store = makeStore(AccountValuesClientFake(balances: [.success([])], valuations: [.success([])]))
    await store.load()
    #expect(store.balances == .loaded([]))
    #expect(store.valuations == .loaded([]))
    #expect(store.summary == nil)
  }

  @Test("A first load that fails says so for each part by itself")
  func failures() async {
    let client = AccountValuesClientFake(
      balances: [.failure(SureAPIError.decoding)], valuations: [.failure(SureAPIError.forbidden)]
    )
    let store = makeStore(client)
    await store.load()
    #expect(store.balances == .failed(DataFailure.malformed.localizedDescription))
    #expect(store.valuations == .failed(DataFailure.authorization.localizedDescription))
  }

  @Test("A failed refresh keeps what is shown, and a cancelled first load starts over")
  func refreshAndCancel() async {
    let points = [Self.point(1, day: 1, cents: 1)]
    let values = [Self.valuation(1, day: 1)]
    let client = AccountValuesClientFake(
      balances: [.success(points), .failure(URLError(.notConnectedToInternet))],
      valuations: [.success(values), .failure(SureAPIError.server(500))]
    )
    let store = makeStore(client)
    await store.load()
    await store.load()
    #expect(store.balances == .loaded(points))
    #expect(store.valuations == .loaded(values))

    let cancelled = makeStore(AccountValuesClientFake(
      balances: [.failure(CancellationError())], valuations: [.failure(CancellationError())]
    ))
    await cancelled.load()
    #expect(cancelled.balances == .idle && cancelled.valuations == .idle)
  }

  @Test("Another period asks for another window and drops the old line")
  func selectRange() async {
    let client = AccountValuesClientFake(
      balances: [.success([Self.point(1, day: 1, cents: 1)]), .success([Self.point(2, day: 2, cents: 2)])],
      valuations: []
    )
    let store = makeStore(client)
    await store.loadBalances()
    var whileLoading: AccountValuesStore.Load<[AccountBalancePoint]>?
    client.beforeBalances = { whileLoading = store.balances }

    await store.select(.month)

    #expect(whileLoading == .loading)
    #expect(store.range == .month)
    #expect(store.balances == .loaded([Self.point(2, day: 2, cents: 2)]))
    #expect(client.balanceRequests.last?.startDate == Self.day(17, month: 7))
    #expect(client.balanceRequests.last?.endDate == Self.day(15))
    // Choosing the same period again asks for nothing.
    await store.select(.month)
    #expect(client.balanceRequests.count == 2)
  }

  @Test("A new value goes to the server, joins the list in date order and refreshes the balance")
  func create() async {
    let saved = Self.valuation(2, day: 10, amount: 250)
    let client = AccountValuesClientFake(
      balances: [.success([]), .success([Self.point(1, day: 10, cents: 25_000)])],
      valuations: [.success([Self.valuation(1, day: 12), Self.valuation(3, day: 5)])],
      writes: [.success(saved)]
    )
    var changes = 0
    let store = makeStore(client, didChange: { changes += 1 })
    await store.load()
    let draft = AccountValuationDraft(amount: 250, date: Self.day(10), notes: "Statement")

    let message = await store.save(draft)

    #expect(message == nil)
    #expect(client.created == [draft])
    #expect(client.updated.isEmpty)
    #expect(store.valuations == .loaded([Self.valuation(1, day: 12), saved, Self.valuation(3, day: 5)]))
    #expect(store.balances == .loaded([Self.point(1, day: 10, cents: 25_000)]))
    #expect(changes == 1)
  }

  @Test("A correction replaces the old value in place")
  func update() async {
    let old = Self.valuation(1, day: 12)
    let corrected = AccountValuation(
      id: old.id, accountID: Self.accountID, date: Self.day(11), currency: Self.usd,
      amountText: "90", amount: 90, notes: "Typo"
    )
    let client = AccountValuesClientFake(
      balances: [.success([]), .success([])], valuations: [.success([old, Self.valuation(2, day: 5)])],
      writes: [.success(corrected)]
    )
    let store = makeStore(client)
    await store.load()
    let draft = AccountValuationDraft(amount: 90, date: Self.day(11), notes: "Typo")

    #expect(await store.save(draft, replacing: old) == nil)

    #expect(client.updated.map { $0.id } == [old.id])
    #expect(client.updated.map { $0.draft } == [draft])
    #expect(client.created.isEmpty)
    #expect(store.valuations == .loaded([corrected, Self.valuation(2, day: 5)]))
  }

  @Test("A refused write changes nothing and says why", arguments: [
    (SureAPIError.forbidden, "This sign-in can only read. Use an API key that can also write."),
    (SureAPIError.validation, "Sure did not accept that. Check the amount and date."),
    (SureAPIError.transport, "Couldn’t reach Sure. Check for changes before trying again.")
  ])
  func writeFails(error: SureAPIError, expected: String) async {
    let values = [Self.valuation(1, day: 12)]
    let client = AccountValuesClientFake(balances: [.success([])], valuations: [.success(values)], writes: [.failure(error)])
    var changes = 0
    let store = makeStore(client, didChange: { changes += 1 })
    await store.load()

    let message = await store.save(AccountValuationDraft(amount: 1, date: Self.day(1), notes: ""))

    #expect(message == expected)
    #expect(store.valuations == .loaded(values))
    #expect(client.balanceRequests.count == 1)
    #expect(changes == 0)
  }

  @Test("A value saved while the list had failed loads the list again")
  func saveAfterFailedList() async {
    let saved = Self.valuation(1, day: 10)
    let client = AccountValuesClientFake(
      balances: [.success([]), .success([])],
      valuations: [.failure(SureAPIError.server(500)), .success([saved])], writes: [.success(saved)]
    )
    let store = makeStore(client)
    await store.load()
    #expect(await store.save(AccountValuationDraft(amount: 100, date: Self.day(10), notes: "")) == nil)
    #expect(store.valuations == .loaded([saved]))
  }

  @Test("A value shows exactly when Sure sent a number, and in Sure's words otherwise")
  func displayAmount() {
    #expect(Self.valuation(1, day: 1, amount: nil).displayAmount == "$100.00")
    let exact = Self.valuation(1, day: 1, amount: Decimal(string: "1250.5"))
    #expect(exact.displayAmount == FinanceFormatters.currency(DecimalMoney(amount: Decimal(string: "1250.5")!, currency: Self.usd)))
  }

  @Test("Only an account Sure holds gets a store")
  func factory() {
    let account = FinanceAccount(
      id: Self.accountID, name: "Card", institution: "Bank", kind: .credit,
      balance: Money(minorUnits: 5_000, currency: Self.usd), tintName: "blue"
    )
    let factory = AccountValuesStoreFactory(
      client: AccountValuesClientFake(balances: [], valuations: []), calendar: BillFixture.calendar,
      now: { BillFixture.now }, accounts: { [account] }
    )
    #expect(factory.makeStore(accountID: BillFixture.id(999)) == nil)
    #expect(factory.makeStore(accountID: Self.accountID)?.account
      == .init(id: Self.accountID, name: "Card", currency: Self.usd, isLiability: true))
  }

  @Test("A typed value may be zero or below zero, but must be a number")
  func amountParser() {
    let posix = Locale(identifier: "en_US_POSIX")
    #expect(AccountValueAmountParser.parse("1250.50", locale: posix) == Decimal(string: "1250.5"))
    #expect(AccountValueAmountParser.parse("12,5", locale: posix) == Decimal(string: "12.5"))
    #expect(AccountValueAmountParser.parse("0", locale: posix) == 0)
    #expect(AccountValueAmountParser.parse(" 0,00 ", locale: posix) == 0)
    #expect(AccountValueAmountParser.parse("-40", locale: posix) == -40)
    #expect(AccountValueAmountParser.parse("−40.25", locale: posix) == Decimal(string: "-40.25"))
    for text in ["", "-", ".", "abc", "1.2.3x", "--5", "0.0.0"] {
      #expect(AccountValueAmountParser.parse(text, locale: posix) == nil)
    }
  }
}

@MainActor
private final class AccountValuesClientFake: AccountValuesClient {
  var balances: [Result<[AccountBalancePoint], any Error>]
  var valuations: [Result<[AccountValuation], any Error>]
  var writes: [Result<AccountValuation, any Error>]
  var beforeBalances: (() -> Void)?
  var beforeValuations: (() -> Void)?
  private(set) var balanceRequests: [AccountBalanceRequest] = []
  private(set) var valuationAccounts: [UUID] = []
  private(set) var created: [AccountValuationDraft] = []
  private(set) var updated: [(id: UUID, draft: AccountValuationDraft)] = []

  init(
    balances: [Result<[AccountBalancePoint], any Error>], valuations: [Result<[AccountValuation], any Error>],
    writes: [Result<AccountValuation, any Error>] = []
  ) {
    self.balances = balances
    self.valuations = valuations
    self.writes = writes
  }

  func fetchBalances(_ request: AccountBalanceRequest) async throws -> [AccountBalancePoint] {
    balanceRequests.append(request)
    beforeBalances?()
    return try balances.removeFirst().get()
  }

  func fetchValuations(accountID: UUID) async throws -> [AccountValuation] {
    valuationAccounts.append(accountID)
    beforeValuations?()
    return try valuations.removeFirst().get()
  }

  func createValuation(_ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    created.append(draft)
    return try writes.removeFirst().get()
  }

  func updateValuation(id: UUID, _ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    updated.append((id, draft))
    return try writes.removeFirst().get()
  }
}
