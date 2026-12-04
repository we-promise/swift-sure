import Foundation
@testable import Sure

enum LedgerFixture {
  static let accountID = UUID(uuidString: "00000000-0000-4000-8000-0000000000a1")!
  static let otherAccountID = UUID(uuidString: "00000000-0000-4000-8000-0000000000a2")!
  /// 2027-01-15 08:00:00 UTC.
  static let referenceDate = Date(timeIntervalSince1970: 1_800_000_000)

  static var utcCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    return calendar
  }

  static func id(_ value: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", value))!
  }

  static func transaction(
    _ value: Int,
    accountID: UUID = accountID,
    minorUnits: Int64 = 1_234,
    currency: String = "USD",
    isCredit: Bool = false,
    merchantName: String? = "Corner Shop",
    type: LocalLedgerTransactionType = .pointOfSale,
    status: LocalLedgerTransactionStatus = .booked,
    transactedAt: Date = referenceDate,
    postedAt: Date? = nil
  ) -> LocalLedgerTransaction {
    LocalLedgerTransaction(
      id: id(value),
      accountID: accountID,
      amount: Money(minorUnits: minorUnits, currency: CurrencyCode(currency)!),
      isCredit: isCredit,
      transactionDescription: "CARD PURCHASE \(value)",
      merchantName: merchantName,
      type: type,
      status: status,
      transactedAt: transactedAt,
      postedAt: postedAt
    )
  }

  static func changes(
    upserted: [LocalLedgerTransaction] = [],
    deletedIDs: [UUID] = [],
    checkpoint: String = "checkpoint-1"
  ) -> WalletLedgerChanges {
    WalletLedgerChanges(upserted: upserted, deletedIDs: deletedIDs, nextCheckpoint: Data(checkpoint.utf8))
  }

  /// One day either side of the reference date.
  static var surroundingDays: DateInterval {
    DateInterval(start: referenceDate.addingTimeInterval(-86_400), end: referenceDate.addingTimeInterval(86_400))
  }
}

actor WalletLedgerSourceFake: WalletLedgerSourcing {
  enum Step {
    case changes(WalletLedgerChanges)
    case failure(Error)
  }

  private var steps: [Step]
  private var gate: CheckedContinuation<Void, Never>?
  private var isHeld: Bool
  private(set) var requestedCheckpoints: [Data?] = []

  init(steps: [Step], holdFirstRead: Bool = false) {
    self.steps = steps
    isHeld = holdFirstRead
  }

  func changes(since checkpoint: Data?) async throws -> WalletLedgerChanges {
    requestedCheckpoints.append(checkpoint)
    if isHeld {
      // Only the first read is held, so an unexpected overlapping read
      // shows up in `requestedCheckpoints` instead of hanging the test.
      isHeld = false
      await withCheckedContinuation { gate = $0 }
    }
    guard !steps.isEmpty else { throw WalletLedgerSourceError.unavailable }
    switch steps.removeFirst() {
    case .changes(let changes): return changes
    case .failure(let error): throw error
    }
  }

  /// Lets the held read finish, once it has started.
  func release() async {
    while gate == nil { await Task.yield() }
    gate?.resume()
    gate = nil
  }
}

actor WalletLedgerImporterFake: WalletLedgerImporting {
  private var failure: Error?
  private(set) var importCount = 0

  init(failure: Error? = nil) {
    self.failure = failure
  }

  func importChanges() async throws {
    importCount += 1
    if let failure { throw failure }
  }
}
