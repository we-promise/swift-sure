import Foundation
import Observation

/// What a Sure server holds for investments: the holdings of each account on
/// its latest day, and the trades of the last year. One store covers every
/// account; a store made by `scoped(to:)` covers one.
@MainActor
@Observable
final class InvestmentsStore {
  struct Snapshot: Equatable {
    var groups: [HoldingGroup]
    var trades: [Trade]

    var isEmpty: Bool { groups.isEmpty && trades.isEmpty }
  }

  enum State: Equatable {
    case idle
    case loading
    case loaded(Snapshot)
    case failed(String)
  }

  /// How far back holdings are read. Sure records them day by day, so a
  /// month is enough to find each account's latest day.
  static let holdingDays = 31
  /// How far back trades are read.
  static let tradeDays = 365
  /// How far back a security's prices are read.
  static let priceDays = 90

  private(set) var state: State = .idle
  /// Why the last change did not go through.
  var actionError: String?
  /// Trades with a change on its way to the server.
  private(set) var changing: Set<UUID> = []
  /// Every security Sure knows, for choosing one in a new trade. Empty until loaded.
  private(set) var securities: [InvestmentSecurity] = []

  /// The one account this store covers. Nil covers them all.
  let accountID: UUID?
  private let client: any InvestmentsClient
  private let calendar: Calendar
  private let now: () -> Date
  private let accountsProvider: () -> [FinanceAccount]
  private let didChange: () -> Void
  private var generation = 0

  init(
    client: any InvestmentsClient, calendar: Calendar, now: @escaping () -> Date,
    accountID: UUID? = nil,
    accounts: @escaping () -> [FinanceAccount] = { [] },
    didChange: @escaping () -> Void = {}
  ) {
    self.client = client
    self.calendar = calendar
    self.now = now
    self.accountID = accountID
    accountsProvider = accounts
    self.didChange = didChange
  }

  var snapshot: Snapshot? {
    if case .loaded(let snapshot) = state { return snapshot }
    return nil
  }

  /// A store for one account. A trade written through it also brings this
  /// store up to date.
  func scoped(to accountID: UUID) -> InvestmentsStore {
    InvestmentsStore(
      client: client, calendar: calendar, now: now, accountID: accountID, accounts: accountsProvider,
      didChange: { [weak self] in
        guard let self else { return }
        didChange()
        Task { await self.load() }
      }
    )
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
    actionError = nil
    changing = []
    securities = []
  }

  func load() async {
    let request = generation
    let previous = snapshot
    if previous == nil { state = .loading }
    do {
      guard let holdingStart = start(daysBack: Self.holdingDays),
            let tradeStart = start(daysBack: Self.tradeDays) else { throw DataFailure.unknown }
      let holdings = try await client.fetchHoldings(accountID: accountID, from: holdingStart)
      let trades = try await client.fetchTrades(accountID: accountID, from: tradeStart)
      guard request == generation else { return }
      state = .loaded(Snapshot(groups: HoldingGroup.latest(from: holdings), trades: trades))
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if previous == nil { state = .idle }
      } else if previous == nil {
        state = .failed(failure.localizedDescription)
      }
    }
  }

  /// A failure leaves the list as it was and is tried again on the next ask.
  func loadSecurities() async {
    let request = generation
    guard let loaded = try? await client.fetchSecurities(), request == generation else { return }
    securities = loaded
  }

  /// The trade as it stands now, or nil once it is gone.
  func trade(id: UUID) -> Trade? {
    snapshot?.trades.first { $0.id == id }
  }

  /// The accounts a trade can go in: investment accounts and any account
  /// that already holds something, by name.
  var accounts: [FinanceAccount] {
    let holding = Set(snapshot?.groups.map(\.accountID) ?? [])
    return accountsProvider()
      .filter { $0.kind == .investment || holding.contains($0.id) }
      .filter { accountID == nil || $0.id == accountID }
      .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  /// A store for one security's facts and prices.
  func securityDetail(id: UUID) -> SecurityDetailStore {
    SecurityDetailStore(client: client, securityID: id, calendar: calendar, now: now)
  }

  /// Adds a trade, then loads the new picture. Returns why it did not go
  /// through, or nil when the server took it.
  func add(_ draft: TradeDraft) async -> String? {
    do {
      try await client.createTrade(draft)
    } catch {
      return Self.message(error)
    }
    await didWrite()
    return nil
  }

  /// Changes a trade. The list follows the server's answer in place, then
  /// the holdings are read again. Returns why it did not go through, or nil.
  func update(_ trade: Trade, _ change: TradeChange) async -> String? {
    guard changing.insert(trade.id).inserted else { return nil }
    defer { changing.remove(trade.id) }
    let request = generation
    do {
      let saved = try await client.updateTrade(id: trade.id, change)
      guard request == generation else { return nil }
      if var snapshot = self.snapshot, let index = snapshot.trades.firstIndex(where: { $0.id == saved.id }) {
        snapshot.trades[index] = saved
        state = .loaded(snapshot)
      }
    } catch {
      return Self.message(error)
    }
    await didWrite()
    return nil
  }

  /// Deletes a trade. Returns true when the server took it.
  @discardableResult
  func delete(_ trade: Trade) async -> Bool {
    guard changing.insert(trade.id).inserted else { return false }
    defer { changing.remove(trade.id) }
    actionError = nil
    let request = generation
    do {
      try await client.deleteTrade(id: trade.id)
    } catch {
      let failure = TransactionEditingFailure(error)
      if !failure.isCancellation { actionError = Self.message(error) }
      return false
    }
    guard request == generation else { return false }
    if var snapshot = self.snapshot {
      snapshot.trades.removeAll { $0.id == trade.id }
      state = .loaded(snapshot)
    }
    await didWrite()
    return true
  }

  private func didWrite() async {
    didChange()
    await load()
  }

  private func start(daysBack days: Int) -> LocalDate? {
    calendar.date(byAdding: .day, value: -days, to: now()).flatMap { try? LocalDate($0, in: calendar) }
  }

  /// Why a trade did not go through, in words for the person.
  static func message(_ error: any Error) -> String {
    if DataFailure(error) == .validation {
      return String(localized: "Sure did not accept that trade. Check the security, the quantity and the price.")
    }
    return TransactionEditingFailure(error).message
  }
}
