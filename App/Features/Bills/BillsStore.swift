import Foundation
import Observation

/// This month's bills, worked out from Sure's repeating payments.
@MainActor
@Observable
final class BillsStore {
  struct Snapshot: Equatable {
    /// Confirmed monthly bills and where each stands this month.
    var statuses: [BillStatus]
    /// Confirmed bills that do not repeat monthly.
    var others: [Bill]
    /// Repeating payments Sure has spotted but nobody has confirmed.
    var suggestions: [Bill]

    var outgoing: [BillStatus] { statuses.filter { !$0.bill.isIncome } }
    var incoming: [BillStatus] { statuses.filter(\.bill.isIncome) }
    var unpaid: [BillStatus] { outgoing.filter { !$0.isPaid } }
    var paid: [BillStatus] { outgoing.filter(\.isPaid) }
    var isEmpty: Bool { statuses.isEmpty && others.isEmpty }

    /// The sum of these bills. Bills in different currencies are never added
    /// together: each currency gets its own sum, the most used one first.
    static func total(_ list: [BillStatus]) -> String? {
      var sums: [CurrencyCode: Money] = [:]
      var counts: [CurrencyCode: Int] = [:]
      for status in list {
        let amount = status.amount
        guard let sum = (sums[amount.currency] ?? Money(minorUnits: 0, currency: amount.currency)).adding(amount) else {
          return nil
        }
        sums[amount.currency] = sum
        counts[amount.currency, default: 0] += 1
      }
      guard !sums.isEmpty else { return nil }
      return sums.keys
        .sorted { (counts[$1] ?? 0, $0.rawValue) < (counts[$0] ?? 0, $1.rawValue) }
        .compactMap { sums[$0].map { FinanceFormatters.currency($0) } }
        .joined(separator: " + ")
    }
  }

  enum State: Equatable {
    case idle
    case loading
    case loaded(Snapshot)
    case failed(String)
  }

  private(set) var state: State = .idle
  /// Why the last change did not go through.
  var actionError: String?
  /// Bills with a change on its way to the server.
  private(set) var changing: Set<UUID> = []

  private let client: any BillsClient
  private let history: any TransactionHistoryClient
  private let calendar: Calendar
  private let now: () -> Date
  private let accountsProvider: () -> [FinanceAccount]
  private var generation = 0
  /// What the last load brought, kept so a change can redraw the lists
  /// without asking the server for everything again.
  /// Nil means history is unavailable. An empty array is a completed read.
  private var loaded: (bills: [Bill], transactions: [FinanceTransaction]?, date: Date)?

  init(
    client: any BillsClient, history: any TransactionHistoryClient,
    calendar: Calendar, now: @escaping () -> Date,
    accounts: @escaping () -> [FinanceAccount] = { [] }
  ) {
    accountsProvider = accounts
    self.client = client
    self.history = history
    self.calendar = calendar
    self.now = now
  }

  var snapshot: Snapshot? {
    if case .loaded(let snapshot) = state { return snapshot }
    return nil
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
    actionError = nil
    changing = []
    loaded = nil
  }

  /// A bill as it stands after the last load or change.
  func bill(_ id: UUID) -> Bill? { loaded?.bills.first { $0.id == id } }

  /// Where a monthly bill stands this month, after the last load or change.
  func status(_ id: UUID) -> BillStatus? { snapshot?.statuses.first { $0.bill.id == id } }

  func load() async {
    let request = generation
    let previous = snapshot
    if previous == nil { state = .loading }
    do {
      let date = now()
      let bills = try await client.fetchBills()
      guard request == generation else { return }
      let transactions = try await paymentsIfNeeded(for: bills, date: date)
      guard request == generation else { return }
      show(bills: bills, transactions: transactions, date: date)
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

  private func paymentsIfNeeded(for bills: [Bill], date: Date) async throws -> [FinanceTransaction]? {
    guard bills.contains(where: { $0.status == .active && $0.isMonthly }) else { return nil }
    guard let window = BillSchedule.window(now: date, calendar: calendar) else { throw DataFailure.validation }
    return try await history.fetchTransactions(TransactionHistoryRequest(dateWindow: window))
  }

  private func show(bills: [Bill], transactions: [FinanceTransaction]?, date: Date) {
    loaded = (bills, transactions, date)
    state = .loaded(Snapshot(
      statuses: BillSchedule.statuses(bills: bills, transactions: transactions ?? [], now: date, calendar: calendar),
      others: bills.filter { $0.status == .active && !$0.isMonthly },
      suggestions: BillSchedule.suggestions(from: bills)
    ))
  }

  /// The accounts a new bill can be paid from, by name.
  var accounts: [FinanceAccount] {
    accountsProvider().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
  }

  /// Adds a bill entered by hand, then loads the new picture. Returns why it
  /// did not go through, or nil when the server took it.
  func add(name: String, amount: Money, dayOfMonth: Int, accountID: UUID, autopay: Bool) async -> String? {
    guard let cycle = BillSchedule.cycle(day: dayOfMonth, now: now(), calendar: calendar) else {
      return DataFailure.unknown.localizedDescription
    }
    do {
      _ = try await client.createBill(BillDraft(
        name: name, amount: amount, dayOfMonth: dayOfMonth, accountID: accountID, autopay: autopay,
        lastOccurrenceDate: cycle.last, nextExpectedDate: cycle.next
      ))
    } catch {
      return TransactionEditingFailure(error).message
    }
    await load()
    return nil
  }

  /// Starts or stops tracking a repeating payment, then loads the new picture.
  /// Returns true when the server took the change.
  @discardableResult
  func setTracked(_ tracked: Bool, _ bill: Bill) async -> Bool {
    guard changing.insert(bill.id).inserted else { return false }
    defer { changing.remove(bill.id) }
    actionError = nil
    do {
      try await client.setBill(id: bill.id, tracked: tracked)
    } catch {
      let failure = TransactionEditingFailure(error)
      if !failure.isCancellation { actionError = failure.message }
      return false
    }
    await load()
    return true
  }

  /// Sends what changed on a bill and puts Sure's answer in its place in the
  /// lists. Returns why it did not go through, or nil when the server took it
  /// or nothing was changed.
  func update(_ bill: Bill, dayOfMonth: Int, autopay: Bool, notes: String, paymentLink: String) async -> String? {
    var changes = BillChanges()
    if bill.isMonthly, dayOfMonth != bill.expectedDayOfMonth {
      guard let cycle = BillSchedule.cycle(day: dayOfMonth, now: now(), calendar: calendar) else {
        return DataFailure.unknown.localizedDescription
      }
      changes.dayOfMonth = dayOfMonth
      changes.nextExpectedDate = cycle.next
    }
    if autopay != bill.autopay { changes.autopay = autopay }
    let notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
    if notes != (bill.notes ?? "") { changes.notes = notes }
    let link = paymentLink.trimmingCharacters(in: .whitespacesAndNewlines)
    if link != (bill.paymentURL?.absoluteString ?? "") { changes.paymentLink = link }
    guard !changes.isEmpty else { return nil }

    let request = generation
    do {
      let updated = try await client.updateBill(id: bill.id, changes)
      guard request == generation else { return nil }
      await apply(updated, request: request)
      return nil
    } catch {
      let failure = TransactionEditingFailure(error)
      return DataFailure(error) == .validation
        ? String(localized: "Sure did not accept that. Check the payment link.")
        : failure.message
    }
  }

  /// A schedule change on the server can make this the first monthly bill.
  /// The edit already succeeded even if the payment lookup fails.
  private func apply(_ updated: Bill, request: Int) async {
    guard let current = loaded, current.bills.contains(where: { $0.id == updated.id }) else {
      await load()
      return
    }

    var payments = current.transactions
    var historyFailure: DataFailure?
    if payments == nil {
      do {
        payments = try await paymentsIfNeeded(for: [updated], date: current.date)
      } catch {
        historyFailure = DataFailure(error)
      }
    }

    // Another bill may have changed while the payment request was in flight.
    guard request == generation, var latest = loaded, latest.date == current.date,
          let index = latest.bills.firstIndex(where: { $0.id == updated.id }) else { return }
    latest.bills[index] = updated
    if let historyFailure, latest.transactions == nil {
      loaded = latest
      state = .failed(historyFailure.localizedDescription)
      return
    }
    show(bills: latest.bills, transactions: latest.transactions ?? payments, date: latest.date)
  }

  /// Deletes a bill on the server, then takes it out of the lists. Returns
  /// true when the server took the change.
  @discardableResult
  func delete(_ bill: Bill) async -> Bool {
    guard changing.insert(bill.id).inserted else { return false }
    defer { changing.remove(bill.id) }
    actionError = nil
    let request = generation
    do {
      try await client.deleteBill(id: bill.id)
    } catch {
      let failure = TransactionEditingFailure(error)
      if !failure.isCancellation { actionError = failure.message }
      return false
    }
    guard request == generation else { return true }
    if let loaded {
      show(bills: loaded.bills.filter { $0.id != bill.id }, transactions: loaded.transactions, date: loaded.date)
    }
    return true
  }
}

extension Bill {
  /// The usual amount as lists show it: money coming in carries a plus sign.
  var displayAmount: String {
    let formatted = FinanceFormatters.currency(amount)
    return isIncome ? "+\(formatted)" : formatted
  }

  var kindLabel: String {
    switch kind {
    case .subscription: String(localized: "Subscription")
    case .installment: String(localized: "Installment")
    case .income: String(localized: "Money in")
    case .transfer: String(localized: "Transfer")
    case .bill: String(localized: "Bill")
    case .other: String(localized: "Repeating payment")
    }
  }

  /// "Monthly, on the 5th".
  var monthlyLine: String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .ordinal
    let day = formatter.string(from: NSNumber(value: expectedDayOfMonth)) ?? String(expectedDayOfMonth)
    return String(localized: "Monthly, on the \(day)")
  }
}
