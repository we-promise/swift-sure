import Foundation

protocol BankConnectionsClient {
  /// The bank and broker feeds Sure syncs, with when each last finished.
  func fetchBankConnections() async throws -> [BankConnection]
}
