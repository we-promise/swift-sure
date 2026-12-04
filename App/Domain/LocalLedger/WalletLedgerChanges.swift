import Foundation

/// What changed in Wallet since a checkpoint.
///
/// `upserted` and `deletedIDs` never name the same transaction. Applying the
/// changes and storing `nextCheckpoint` must happen together, or the next read
/// either repeats or skips changes.
struct WalletLedgerChanges: Equatable, Sendable {
  var upserted: [LocalLedgerTransaction]
  var deletedIDs: [UUID]
  var nextCheckpoint: Data
}
