import Foundation

/// Reads Wallet's transaction history in increments.
protocol WalletLedgerSourcing: Sendable {
  /// Returns everything Wallet holds when `checkpoint` is nil, otherwise only
  /// what changed after it.
  ///
  /// Throws `WalletLedgerSourceError.checkpointInvalid` when Wallet no longer
  /// honors the checkpoint.
  func changes(since checkpoint: Data?) async throws -> WalletLedgerChanges
}

enum WalletLedgerSourceError: Error, Equatable {
  /// Wallet data is absent on this device, or access has not been granted.
  case unavailable
  case checkpointInvalid
  /// Wallet reported a value this build has no mapping for.
  case unsupportedValue
}
