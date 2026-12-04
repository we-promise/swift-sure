import Foundation

/// The on-device store of financial records.
///
/// It belongs to the device, not to a Sure session: signing out of Sure,
/// losing a subscription and switching servers all leave it untouched.
protocol LocalLedger: Sendable {
  /// Nil until Wallet history has been imported at least once.
  func walletCheckpoint() async throws -> WalletLedgerCheckpoint?

  /// Stores the changes and their checkpoint together, or stores neither.
  func apply(_ changes: WalletLedgerChanges, importedAt: Date) async throws

  /// Transactions in the given accounts whose effective date is inside
  /// `interval`, start included and end excluded, newest first. Nil
  /// `accountIDs` means every account.
  func transactions(accountIDs: Set<UUID>?, in interval: DateInterval) async throws -> [LocalLedgerTransaction]
}

enum LocalLedgerError: Error, Equatable {
  /// A stored record no longer decodes into a valid transaction.
  case corruptRecord
  case invalidDateWindow
}
