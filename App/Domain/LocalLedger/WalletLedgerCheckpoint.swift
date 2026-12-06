import Foundation

/// How far the ledger has read Wallet's history, and when it last did.
struct WalletLedgerCheckpoint: Equatable, Sendable {
  /// Opaque to everything except the Wallet source that produced it.
  var data: Data
  var importedAt: Date
}
