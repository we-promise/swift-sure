import Foundation
import Testing
@testable import Sure

@Suite("Local ledger transaction history client")
struct LocalLedgerTransactionHistoryClientTests {
  @Test("Imports first, then lists the account's activity as income and expenses")
  func activity() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let purchase = LedgerFixture.transaction(1, minorUnits: 1_234)
    let refund = LedgerFixture.transaction(2, minorUnits: 500, isCredit: true, merchantName: nil, type: .refund)
    let otherAccount = LedgerFixture.transaction(3, accountID: LedgerFixture.otherAccountID)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [purchase, refund, otherAccount]), importedAt: LedgerFixture.referenceDate
    )
    let importer = WalletLedgerImporterFake()
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger, importer: importer, calendar: LedgerFixture.utcCalendar
    )
    let request = try request()

    let transactions = try await client.fetchTransactions(request)

    #expect(await importer.importCount == 1)
    #expect(Set(transactions.map(\.id)) == [purchase.id, refund.id])
    let listedPurchase = try #require(transactions.first { $0.id == purchase.id })
    #expect(listedPurchase.merchant == "Corner Shop")
    #expect(listedPurchase.category == "Purchase")
    #expect(listedPurchase.kind == .expense)
    #expect(listedPurchase.signedAmount.minorUnits == -1_234)
    #expect(listedPurchase.date == (try LocalDate(year: 2027, month: 1, day: 15)))
    let listedRefund = try #require(transactions.first { $0.id == refund.id })
    #expect(listedRefund.merchant == "CARD PURCHASE 2")
    #expect(listedRefund.category == "Refund")
    #expect(listedRefund.kind == .income)
    #expect(listedRefund.signedAmount.minorUnits == 500)
    #expect(await client.transactionMetadata(for: request) == nil)
  }

  @Test("With no account named, lists activity from every account")
  func everyAccount() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let first = LedgerFixture.transaction(1)
    let second = LedgerFixture.transaction(2, accountID: LedgerFixture.otherAccountID)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [first, second]), importedAt: LedgerFixture.referenceDate
    )
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger, importer: WalletLedgerImporterFake(), calendar: LedgerFixture.utcCalendar
    )

    let transactions = try await client.fetchTransactions(request(accountID: nil))

    #expect(Set(transactions.map(\.id)) == [first.id, second.id])
  }

  @Test("Entries that never moved money are left out", arguments: [
    LocalLedgerTransactionStatus.memo, .rejected, .unknown
  ])
  func hiddenStatuses(status: LocalLedgerTransactionStatus) async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let shown = LedgerFixture.transaction(1, status: .authorized)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [shown, LedgerFixture.transaction(2, status: status)]),
      importedAt: LedgerFixture.referenceDate
    )
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger, importer: WalletLedgerImporterFake(), calendar: LedgerFixture.utcCalendar
    )

    #expect(try await client.fetchTransactions(request()).map(\.id) == [shown.id])
  }

  @Test("The window follows calendar days in the calendar's own time zone")
  func timeZoneWindow() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "Pacific/Auckland"))
    // Auckland is 13 hours ahead of UTC in January.
    let lastMinuteOfTheTenth = try #require(ISO8601DateFormatter().date(from: "2027-01-10T10:59:00Z"))
    let firstMinuteOfTheEleventh = try #require(ISO8601DateFormatter().date(from: "2027-01-10T11:00:00Z"))
    let lastMinuteOfTheNinth = try #require(ISO8601DateFormatter().date(from: "2027-01-09T10:59:00Z"))
    let inside = LedgerFixture.transaction(1, transactedAt: lastMinuteOfTheTenth)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [
        inside,
        LedgerFixture.transaction(2, transactedAt: firstMinuteOfTheEleventh),
        LedgerFixture.transaction(3, transactedAt: lastMinuteOfTheNinth)
      ]),
      importedAt: LedgerFixture.referenceDate
    )
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger, importer: WalletLedgerImporterFake(), calendar: calendar
    )
    let day = try LocalDate(year: 2027, month: 1, day: 10)
    let request = TransactionHistoryRequest(
      accountID: LedgerFixture.accountID, dateWindow: try TransactionDateWindow(startDate: day, endDate: day)
    )

    let transactions = try await client.fetchTransactions(request)

    #expect(transactions.map(\.id) == [inside.id])
    #expect(transactions.map(\.date) == [day])
  }

  @Test("When Wallet cannot be read, history imported earlier is shown and marked as saved")
  func savedHistory() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let transaction = LedgerFixture.transaction(1)
    let importedAt = LedgerFixture.referenceDate.addingTimeInterval(-3_600)
    try await ledger.apply(LedgerFixture.changes(upserted: [transaction]), importedAt: importedAt)
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger,
      importer: WalletLedgerImporterFake(failure: WalletLedgerSourceError.unavailable),
      calendar: LedgerFixture.utcCalendar
    )
    let request = try request()

    #expect(try await client.fetchTransactions(request).map(\.id) == [transaction.id])
    #expect(await client.transactionMetadata(for: request) == ReadMetadata(
      fetchedAt: importedAt, source: .cache, failure: nil
    ))
    #expect(await client.transactionMetadata(for: try self.request(accountID: LedgerFixture.otherAccountID)) == nil)
  }

  @Test("When Wallet cannot be read and nothing was ever imported, the failure is reported")
  func neverImported() async throws {
    let client = LocalLedgerTransactionHistoryClient(
      ledger: try SwiftDataLocalLedger.inMemory(),
      importer: WalletLedgerImporterFake(failure: WalletLedgerSourceError.unavailable),
      calendar: LedgerFixture.utcCalendar
    )
    let request = try request()

    await #expect(throws: WalletLedgerSourceError.unavailable) {
      try await client.fetchTransactions(request)
    }
    #expect(await client.transactionMetadata(for: request) == nil)
  }

  @Test("A cancelled import stays a cancellation even when saved history exists")
  func cancellation() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    try await ledger.apply(
      LedgerFixture.changes(upserted: [LedgerFixture.transaction(1)]), importedAt: LedgerFixture.referenceDate
    )
    let client = LocalLedgerTransactionHistoryClient(
      ledger: ledger, importer: WalletLedgerImporterFake(failure: CancellationError()),
      calendar: LedgerFixture.utcCalendar
    )
    let request = try request()

    await #expect(throws: CancellationError.self) {
      try await client.fetchTransactions(request)
    }
  }

  @Test("Every transaction type has a category label")
  func categoryLabels() {
    let mapper = LocalLedgerTransactionPresentationMapper()
    let labels = LocalLedgerTransactionType.allCases.map(mapper.categoryName)

    #expect(labels.allSatisfy { !$0.isEmpty })
    #expect(Set(labels).count == labels.count)
    #expect(mapper.categoryName(for: .pointOfSale) == "Purchase")
    #expect(mapper.categoryName(for: .unknown) == "Uncategorized")
  }

  /// The 31 days ending on the reference date.
  private func request(accountID: UUID? = LedgerFixture.accountID) throws -> TransactionHistoryRequest {
    TransactionHistoryRequest(
      accountID: accountID,
      dateWindow: try TransactionDateWindow(
        inclusiveDayCount: 31, endingAt: LedgerFixture.referenceDate, calendar: LedgerFixture.utcCalendar
      )
    )
  }
}
