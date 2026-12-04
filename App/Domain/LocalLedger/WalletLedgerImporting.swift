/// Brings the ledger up to date with Wallet.
protocol WalletLedgerImporting: Sendable {
  func importChanges() async throws
}
