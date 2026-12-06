import Foundation

/// One of the two transactions that make up a transfer between accounts.
struct TransferSide: Equatable, Sendable {
  var transactionID: UUID
  var name: String
  var accountID: UUID
  var accountName: String
  var date: LocalDate
  /// As the server signs it: Sure counts money leaving an account as positive.
  var signedAmount: Money
}
