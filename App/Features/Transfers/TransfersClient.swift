import Foundation

/// What Sure has decided about transfers between accounts. Read only.
protocol TransfersClient {
  func fetchTransfers() async throws -> [MatchedTransfer]
  func fetchRejectedTransfers() async throws -> [RejectedTransfer]
}
