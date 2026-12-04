import Foundation

/// One transaction kept in the on-device ledger.
///
/// The amount is a magnitude; `isCredit` carries the direction, exactly as
/// Wallet reports it. No sign is normalized here, so presentation and upload
/// code each apply their own sign once.
struct LocalLedgerTransaction: Equatable, Identifiable, Sendable {
  /// The identifier Wallet assigned, stable across updates to the same entry.
  var id: UUID
  var accountID: UUID
  var amount: Money
  var isCredit: Bool
  var transactionDescription: String
  var merchantName: String?
  var type: LocalLedgerTransactionType
  var status: LocalLedgerTransactionStatus
  var transactedAt: Date
  var postedAt: Date?

  /// The instant used to place the transaction on a calendar day.
  var effectiveDate: Date { postedAt ?? transactedAt }
}
