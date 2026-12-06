import Foundation

/// Two transactions someone has said are not a transfer, so Sure stops
/// pairing them.
struct RejectedTransfer: Equatable, Identifiable, Sendable {
  var id: UUID
  var inflow: TransferSide
  var outflow: TransferSide
}
