import Foundation

/// Serves an on-device account's transactions from the ledger, bringing the
/// ledger up to date with Wallet first.
actor LocalLedgerTransactionHistoryClient: TransactionHistoryClient {
  private let ledger: any LocalLedger
  private let importer: any WalletLedgerImporting
  private let calendar: Calendar
  private var savedRead: (request: TransactionHistoryRequest, metadata: ReadMetadata)?

  init(ledger: any LocalLedger, importer: any WalletLedgerImporting, calendar: Calendar) {
    self.ledger = ledger
    self.importer = importer
    self.calendar = calendar
  }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    guard let accountID = request.accountID else { return [] }
    savedRead = nil

    do {
      try await importer.importChanges()
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      // Wallet refuses reads at times, for instance while the device is
      // locked. History imported earlier is still true, so it is shown and
      // marked as saved. A ledger that was never filled has nothing to show.
      guard let checkpoint = try await ledger.walletCheckpoint() else { throw error }
      savedRead = (request, ReadMetadata(fetchedAt: checkpoint.importedAt, source: .cache, failure: nil))
    }

    let stored = try await ledger.transactions(accountIDs: [accountID], in: try interval(for: request.dateWindow))
    let mapper = LocalLedgerTransactionPresentationMapper()
    return try stored
      .filter(\.status.countsAsActivity)
      .map { try mapper.map($0, calendar: calendar) }
      .filter { request.dateWindow.contains($0.date) }
  }

  func transactionMetadata(for request: TransactionHistoryRequest) async -> ReadMetadata? {
    guard let savedRead, savedRead.request == request else { return nil }
    return savedRead.metadata
  }

  /// The instants covered by the window's calendar days, using the same
  /// calendar rules that assign a transaction to a day.
  private func interval(for window: TransactionDateWindow) throws -> DateInterval {
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.locale = Locale(identifier: "en_US_POSIX")
    gregorian.timeZone = calendar.timeZone
    func startOfDay(_ date: LocalDate) -> Date? {
      gregorian.date(from: DateComponents(year: date.year, month: date.month, day: date.day))
    }
    guard let start = startOfDay(window.startDate),
          let lastDay = startOfDay(window.endDate),
          let end = gregorian.date(byAdding: .day, value: 1, to: lastDay) else {
      throw LocalLedgerError.invalidDateWindow
    }
    return DateInterval(start: start, end: end)
  }
}
