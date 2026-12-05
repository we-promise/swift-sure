import Foundation

protocol BillsClient {
  /// Every repeating payment Sure knows of, confirmed or only suggested.
  func fetchBills() async throws -> [Bill]
  /// Tracks a repeating payment as a bill, or stops tracking it.
  func setBill(id: UUID, tracked: Bool) async throws
}
