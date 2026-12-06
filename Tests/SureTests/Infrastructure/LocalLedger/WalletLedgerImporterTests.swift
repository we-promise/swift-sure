import Foundation
import Testing
@testable import Sure

@Suite("Wallet ledger importer")
struct WalletLedgerImporterTests {
  @Test("The first import reads everything, later imports continue from the stored checkpoint")
  func checkpoints() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let first = LedgerFixture.transaction(1)
    let second = LedgerFixture.transaction(2)
    let source = WalletLedgerSourceFake(steps: [
      .changes(LedgerFixture.changes(upserted: [first], checkpoint: "after-first")),
      .changes(LedgerFixture.changes(upserted: [second], checkpoint: "after-second"))
    ])
    let importer = WalletLedgerImporter(source: source, ledger: ledger, now: { LedgerFixture.referenceDate })

    try await importer.importChanges()
    try await importer.importChanges()

    #expect(await source.requestedCheckpoints == [nil, Data("after-first".utf8)])
    #expect(try await ledger.walletCheckpoint() == WalletLedgerCheckpoint(
      data: Data("after-second".utf8), importedAt: LedgerFixture.referenceDate
    ))
    let stored = try await ledger.transactions(accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays)
    #expect(Set(stored.map(\.id)) == [first.id, second.id])
  }

  @Test("A checkpoint Wallet no longer honors is replaced by one full read")
  func invalidCheckpoint() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let transaction = LedgerFixture.transaction(1)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [transaction], checkpoint: "stale"), importedAt: LedgerFixture.referenceDate
    )
    let source = WalletLedgerSourceFake(steps: [
      .failure(WalletLedgerSourceError.checkpointInvalid),
      .changes(LedgerFixture.changes(upserted: [transaction], checkpoint: "fresh"))
    ])
    let importer = WalletLedgerImporter(source: source, ledger: ledger, now: { LedgerFixture.referenceDate })

    try await importer.importChanges()

    #expect(await source.requestedCheckpoints == [Data("stale".utf8), nil])
    #expect(try await ledger.walletCheckpoint()?.data == Data("fresh".utf8))
    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [transaction])
  }

  @Test("A full read that fails as invalid is reported, not retried")
  func invalidFullRead() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let source = WalletLedgerSourceFake(steps: [.failure(WalletLedgerSourceError.checkpointInvalid)])
    let importer = WalletLedgerImporter(source: source, ledger: ledger, now: { LedgerFixture.referenceDate })

    await #expect(throws: WalletLedgerSourceError.checkpointInvalid) {
      try await importer.importChanges()
    }
    #expect(await source.requestedCheckpoints == [nil])
  }

  @Test("A failed read leaves the ledger and its checkpoint as they were")
  func failedRead() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let transaction = LedgerFixture.transaction(1)
    try await ledger.apply(
      LedgerFixture.changes(upserted: [transaction], checkpoint: "kept"), importedAt: LedgerFixture.referenceDate
    )
    let source = WalletLedgerSourceFake(steps: [.failure(WalletLedgerSourceError.unavailable)])
    let importer = WalletLedgerImporter(
      source: source, ledger: ledger, now: { LedgerFixture.referenceDate.addingTimeInterval(600) }
    )

    await #expect(throws: WalletLedgerSourceError.unavailable) {
      try await importer.importChanges()
    }
    #expect(try await ledger.walletCheckpoint() == WalletLedgerCheckpoint(
      data: Data("kept".utf8), importedAt: LedgerFixture.referenceDate
    ))
    #expect(try await ledger.transactions(
      accountIDs: [LedgerFixture.accountID], in: LedgerFixture.surroundingDays
    ) == [transaction])
  }

  @Test("Overlapping imports never read from the same checkpoint twice")
  func overlappingImports() async throws {
    let ledger = try SwiftDataLocalLedger.inMemory()
    let source = WalletLedgerSourceFake(
      steps: [
        .changes(LedgerFixture.changes(upserted: [LedgerFixture.transaction(1)], checkpoint: "after-first")),
        .changes(LedgerFixture.changes(checkpoint: "after-second"))
      ],
      holdFirstRead: true
    )
    let importer = WalletLedgerImporter(source: source, ledger: ledger, now: { LedgerFixture.referenceDate })
    let secondStarted = AsyncStream<Void>.makeStream()

    let first = Task { try await importer.importChanges() }
    let second = Task {
      secondStarted.continuation.yield()
      try await importer.importChanges()
    }
    for await _ in secondStarted.stream { break }
    await source.release()
    try await first.value
    try await second.value

    // A second read from nil would let an older snapshot overwrite a newer
    // one. The second caller either shares the first pass or follows it.
    let reads = await source.requestedCheckpoints
    #expect(reads.first == .some(nil))
    #expect(!reads.dropFirst().contains(nil))
  }
}
