import Foundation
import Testing
@testable import Sure

@Suite("SwiftData local ledger")
struct SwiftDataLocalLedgerTests {
  @Test("A new ledger has no checkpoint and no transactions")
  func empty() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()

    #expect(try await ledger.walletCheckpoint() == nil)
    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ).isEmpty)
  }

  @Test("Removing everything leaves no transactions and no checkpoint")
  func removeAll() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    try await ledger.apply(
      LedgerFixture.changes(upserted: [LedgerFixture.transaction(1), LedgerFixture.transaction(2)]),
      importedAt: LedgerFixture.referenceDate
    )
    #expect(try await ledger.walletCheckpoint() != nil)

    try await ledger.removeAll()

    #expect(try await ledger.walletCheckpoint() == nil)
    #expect(try await ledger.transactions(accountIDs: nil, in: LedgerFixture.surroundingDays).isEmpty)
  }

  @Test("Applied transactions read back unchanged, newest first")
  func roundTrip() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let older = LedgerFixture.transaction(1, transactedAt: LedgerFixture.referenceDate.addingTimeInterval(-3_600))
    let newer = LedgerFixture.transaction(
      2, minorUnits: 500, isCredit: true, merchantName: nil, type: .refund, status: .pending,
      transactedAt: LedgerFixture.referenceDate.addingTimeInterval(-7_200),
      postedAt: LedgerFixture.referenceDate
    )

    try await ledger.apply(LedgerFixture.changes(upserted: [older, newer]), importedAt: LedgerFixture.referenceDate)

    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [newer, older])
  }

  @Test("Currencies keep their own minor units", arguments: [("JPY", Int64(1_500)), ("KWD", Int64(12_345)), ("USD", Int64(0))])
  func currencies(code: String, minorUnits: Int64) async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let transaction = LedgerFixture.transaction(1, minorUnits: minorUnits, currency: code)

    try await ledger.apply(LedgerFixture.changes(upserted: [transaction]), importedAt: LedgerFixture.referenceDate)

    let stored = try await ledger.transactions(accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays)
    #expect(stored.map(\.amount) == [Money(minorUnits: minorUnits, currency: CurrencyCode(code)!)])
  }

  @Test("Reads cover only the requested accounts and interval, start included and end excluded")
  func readBounds() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let interval = DateInterval(start: LedgerFixture.referenceDate, duration: 86_400)
    let atStart = LedgerFixture.transaction(1, transactedAt: interval.start)
    let beforeStart = LedgerFixture.transaction(2, transactedAt: interval.start.addingTimeInterval(-1))
    let atEnd = LedgerFixture.transaction(3, transactedAt: interval.end)
    let otherAccount = LedgerFixture.transaction(4, accountID: LedgerFixture.otherAccountID, transactedAt: interval.start)
    // Posted inside the interval although the purchase happened before it.
    let postedInside = LedgerFixture.transaction(
      5, transactedAt: interval.start.addingTimeInterval(-86_400), postedAt: interval.start.addingTimeInterval(60)
    )

    try await ledger.apply(
      LedgerFixture.changes(upserted: [atStart, beforeStart, atEnd, otherAccount, postedInside]),
      importedAt: LedgerFixture.referenceDate
    )

    let stored = try await ledger.transactions(accountIDs: [LedgerFixture.accountID], in: interval)
    #expect(stored.map(\.id) == [postedInside.id, atStart.id])
    let both = try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID, LedgerFixture.otherAccountID], in: interval
    )
    #expect(Set(both.map(\.id)) == [postedInside.id, atStart.id, otherAccount.id])
  }

  @Test("An update replaces the stored transaction instead of adding a second one")
  func update() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let pending = LedgerFixture.transaction(1, minorUnits: 1_000, status: .pending)
    var booked = pending
    booked.status = .booked
    booked.amount = Money(minorUnits: 1_150, currency: CurrencyCode("USD")!)
    booked.postedAt = LedgerFixture.referenceDate.addingTimeInterval(600)

    try await ledger.apply(LedgerFixture.changes(upserted: [pending]), importedAt: LedgerFixture.referenceDate)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [booked], checkpoint: "checkpoint-2"), importedAt: LedgerFixture.referenceDate
    )

    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [booked])
  }

  @Test("Deletions remove stored transactions and ignore unknown identifiers")
  func deletion() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let kept = LedgerFixture.transaction(1)
    let removed = LedgerFixture.transaction(2)

    try await ledger.apply(LedgerFixture.changes(upserted: [kept, removed]), importedAt: LedgerFixture.referenceDate)
    try await ledger.apply(
      LedgerFixture.changes(deletedIDs: [removed.id, LedgerFixture.id(99)], checkpoint: "checkpoint-2"),
      importedAt: LedgerFixture.referenceDate
    )

    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [kept])
  }

  @Test("Each apply replaces the checkpoint and its import time")
  func checkpoint() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let later = LedgerFixture.referenceDate.addingTimeInterval(120)

    try await ledger.apply(LedgerFixture.changes(checkpoint: "first"), importedAt: LedgerFixture.referenceDate)
    #expect(try await ledger.walletCheckpoint() == WalletLedgerCheckpoint(
      data: Data("first".utf8), importedAt: LedgerFixture.referenceDate
    ))

    try await ledger.apply(LedgerFixture.changes(checkpoint: "second"), importedAt: later)
    #expect(try await ledger.walletCheckpoint() == WalletLedgerCheckpoint(data: Data("second".utf8), importedAt: later))
  }

  @Test("A batch larger than one lookup is stored once and updated in place")
  func largeBatch() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let transactions = (1...1_201).map { LedgerFixture.transaction($0) }
    let updated = transactions.map { transaction in
      var copy = transaction
      copy.status = .rejected
      return copy
    }

    try await ledger.apply(LedgerFixture.changes(upserted: transactions), importedAt: LedgerFixture.referenceDate)
    try await ledger.apply(
      LedgerFixture.changes(upserted: updated, checkpoint: "checkpoint-2"), importedAt: LedgerFixture.referenceDate
    )

    let stored = try await ledger.transactions(accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays)
    #expect(stored.count == 1_201)
    #expect(stored.allSatisfy { $0.status == .rejected })
  }

  @Test("The ledger file keeps its transactions and checkpoint across launches")
  func persistence() async throws {
    let directory = FileManager.default.temporaryDirectory
      .appending(path: "local-ledger-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storeURL = directory.appending(path: "nested/Ledger.store")
    let transaction = LedgerFixture.transaction(1)

    do {
      let ledger = try SwiftDataLocalLedger.open(at: storeURL)
      try await ledger.apply(LedgerFixture.changes(upserted: [transaction]), importedAt: LedgerFixture.referenceDate)
    }

    let reopened = try SwiftDataLocalLedger.open(at: storeURL)
    #expect(try await reopened.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [transaction])
    #expect(try await reopened.walletCheckpoint()?.data == Data("checkpoint-1".utf8))
  }
}
