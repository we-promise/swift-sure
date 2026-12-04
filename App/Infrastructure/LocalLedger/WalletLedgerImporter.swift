import Foundation

/// Copies Wallet's changes into the ledger, one pass at a time.
actor WalletLedgerImporter: WalletLedgerImporting {
  private let source: any WalletLedgerSourcing
  private let ledger: any LocalLedger
  private let now: @Sendable () -> Date
  private var pass: Task<Void, Error>?

  init(source: any WalletLedgerSourcing, ledger: any LocalLedger, now: @escaping @Sendable () -> Date) {
    self.source = source
    self.ledger = ledger
    self.now = now
  }

  /// Callers that arrive while a pass is running share its outcome. Two passes
  /// from the same checkpoint would read the same changes twice.
  func importChanges() async throws {
    if let pass { return try await pass.value }
    let pass = Task { try await self.runPass() }
    self.pass = pass
    defer { self.pass = nil }
    try await pass.value
  }

  private func runPass() async throws {
    let checkpoint = try await ledger.walletCheckpoint()?.data
    let changes: WalletLedgerChanges
    do {
      changes = try await source.changes(since: checkpoint)
    } catch WalletLedgerSourceError.checkpointInvalid where checkpoint != nil {
      // Wallet discards old history tokens. Reading everything again is safe
      // because stored transactions are matched by identifier, not appended.
      changes = try await source.changes(since: nil)
    }
    try await ledger.apply(changes, importedAt: now())
  }
}
