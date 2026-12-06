import Foundation

/// Two transactions Sure treats as one movement of money between accounts.
struct MatchedTransfer: Equatable, Identifiable, Sendable {
  enum Status: String, Equatable, Sendable {
    /// Sure paired them and nobody has confirmed it yet.
    case pending
    case confirmed
  }

  enum Kind: Equatable, Sendable {
    case transfer
    case liabilityPayment
    case loanPayment
  }

  var id: UUID
  var status: Status
  var kind: Kind
  var date: LocalDate
  /// How much moved, without a sign.
  var amount: Money
  var notes: String?
  /// The transaction in the account the money arrived in.
  var inflow: TransferSide
  /// The transaction in the account the money left.
  var outflow: TransferSide
}
