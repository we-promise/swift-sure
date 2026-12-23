import Foundation

/// What a write did to one transaction, so open lists can follow without
/// loading again.
enum TransactionChange: Equatable, Sendable {
  /// Added, or changed: the transaction as the server now has it.
  case saved(FinanceTransaction)
  case deleted(UUID)
}
