import Foundation

/// Bank connections in each sync state, timed against the clock the row reads.
struct FixtureBankConnections: BankConnectionsClient {
  func fetchBankConnections() async throws -> [BankConnection] {
    let now = Date.now
    return [
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c001")!, name: "First Harbor Bank",
        linkedAccountCount: 3, lastSyncedAt: now.addingTimeInterval(-2 * 3_600), health: .ok),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c002")!, name: "Northwind Brokerage",
        linkedAccountCount: 1, lastSyncedAt: now.addingTimeInterval(-26 * 3_600), health: .syncing),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c003")!, name: "Coastal Credit Union",
        linkedAccountCount: 2, lastSyncedAt: now.addingTimeInterval(-3 * 86_400), health: .failed),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c004")!, name: "Summit Card",
        linkedAccountCount: 1, lastSyncedAt: now.addingTimeInterval(-9 * 86_400), health: .needsReconnect)
    ]
  }
}
