import Foundation
import Observation

/// One Sure account's balance day by day and the values recorded for it.
/// Read live and written straight to the server; nothing is kept on the device.
@MainActor
@Observable
final class AccountValuesStore {
  struct Account: Equatable {
    var id: UUID
    var name: String
    var currency: CurrencyCode
    /// Sure holds what is owed as a positive balance.
    var isLiability: Bool
  }

  /// How far back the balance line reaches.
  enum Range: CaseIterable, Identifiable {
    case month, quarter, year

    var id: Self { self }

    var days: Int {
      switch self {
      case .month: 30
      case .quarter: 90
      case .year: 365
      }
    }
  }

  enum Load<Value: Equatable>: Equatable {
    case idle
    case loading
    case loaded(Value)
    case failed(String)
  }

  /// What the balance did over the window, signed as the app shows balances.
  struct BalanceSummary: Equatable {
    var first: AccountBalancePoint
    var latest: AccountBalancePoint
    var lowest: Money
    var highest: Money
    /// Latest minus first; nil only if that cannot be held.
    var change: Money?
  }

  let account: Account
  private(set) var range: Range = .quarter
  /// Oldest first, signed as the app shows balances: a debt is below zero.
  private(set) var balances: Load<[AccountBalancePoint]> = .idle
  /// Newest first.
  private(set) var valuations: Load<[AccountValuation]> = .idle

  private let client: any AccountValuesClient
  private let calendar: Calendar
  private let now: () -> Date
  private let didChange: () -> Void
  private var balanceRequest = 0

  init(
    account: Account, client: any AccountValuesClient, calendar: Calendar,
    now: @escaping () -> Date, didChange: @escaping () -> Void = {}
  ) {
    self.account = account
    self.client = client
    self.calendar = calendar
    self.now = now
    self.didChange = didChange
  }

  var summary: BalanceSummary? {
    guard case .loaded(let points) = balances, let first = points.first, let latest = points.last,
          let lowest = points.map(\.balance.minorUnits).min(),
          let highest = points.map(\.balance.minorUnits).max() else { return nil }
    return BalanceSummary(
      first: first, latest: latest,
      lowest: Money(minorUnits: lowest, currency: account.currency),
      highest: Money(minorUnits: highest, currency: account.currency),
      change: latest.balance.subtracting(first.balance)
    )
  }

  func load() async {
    async let history: Void = loadBalances()
    async let values: Void = loadValuations()
    _ = await (history, values)
  }

  func select(_ range: Range) async {
    guard range != self.range else { return }
    self.range = range
    // Another window is another line; the old one must not stand in for it.
    balances = .loading
    await loadBalances()
  }

  func loadBalances() async {
    balanceRequest &+= 1
    let request = balanceRequest
    let hadPoints = if case .loaded = balances { true } else { false }
    if !hadPoints { balances = .loading }
    do {
      let date = now()
      guard let start = calendar.date(byAdding: .day, value: -(range.days - 1), to: date) else {
        throw DataFailure.unknown
      }
      let points = try await client.fetchBalances(AccountBalanceRequest(
        accountID: account.id, currency: account.currency,
        startDate: try LocalDate(start, in: calendar), endDate: try LocalDate(date, in: calendar)
      ))
      guard request == balanceRequest else { return }
      balances = .loaded(points.map(displayed))
    } catch {
      guard request == balanceRequest else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if !hadPoints { balances = .idle }
      } else if !hadPoints {
        // A failed refresh keeps the line already drawn; its dates say how old it is.
        balances = .failed(failure.localizedDescription)
      }
    }
  }

  func loadValuations() async {
    let hadValues = if case .loaded = valuations { true } else { false }
    if !hadValues { valuations = .loading }
    do {
      valuations = .loaded(try await client.fetchValuations(accountID: account.id))
    } catch {
      let failure = DataFailure(error)
      if failure == .cancelled {
        if !hadValues { valuations = .idle }
      } else if !hadValues {
        valuations = .failed(failure.localizedDescription)
      }
    }
  }

  /// Records a new value, or corrects `existing`. The server is asked first
  /// and the list follows its answer. Returns why it did not go through, or
  /// nil when Sure took it.
  func save(_ draft: AccountValuationDraft, replacing existing: AccountValuation? = nil) async -> String? {
    let saved: AccountValuation
    do {
      if let existing {
        saved = try await client.updateValuation(id: existing.id, draft, accountID: account.id)
      } else {
        saved = try await client.createValuation(draft, accountID: account.id)
      }
    } catch {
      return TransactionEditingFailure(error).message
    }
    if case .loaded(var list) = valuations {
      // Sure keeps one value a day, so a new one for a day that had one replaces it.
      list.removeAll { $0.id == saved.id || $0.id == existing?.id }
      list.append(saved)
      valuations = .loaded(list.sorted { $0.date > $1.date })
    } else {
      await loadValuations()
    }
    // The account's balance, and so net worth, follows a recorded value.
    didChange()
    await loadBalances()
    return nil
  }

  /// Sure stores debt as a positive balance. It is turned once, here, so the
  /// line reads like the account's card: what is owed sits below zero.
  private func displayed(_ point: AccountBalancePoint) -> AccountBalancePoint {
    guard account.isLiability, point.balance.minorUnits != Int64.min else { return point }
    var point = point
    point.balance.minorUnits = -point.balance.minorUnits
    return point
  }
}

extension AccountValuation {
  /// Exact and in the person's own format when Sure sent a number; otherwise
  /// Sure's own words.
  var displayAmount: String {
    amount.map { FinanceFormatters.currency(DecimalMoney(amount: $0, currency: currency)) } ?? amountText
  }
}
