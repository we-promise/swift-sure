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

  /// Each connection's accounts, in the numbers it reports, and one account
  /// entered by hand that no connection feeds.
  static let accounts: [FinanceAccount] = {
    let usd = CurrencyCode("USD")!
    func account(_ id: Int, _ name: String, _ institution: String, _ kind: AccountKind, _ cents: Int64) -> FinanceAccount {
      FinanceAccount(id: UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", 900 + id))!, name: name,
        institution: institution, kind: kind, balance: Money(minorUnits: cents, currency: usd), tintName: "blue",
        isLiability: kind == .credit)
    }
    return [
      account(1, "Everyday Checking", "First Harbor Bank", .cash, 482_315),
      account(2, "High-Yield Savings", "First Harbor Bank", .cash, 1_250_000),
      account(3, "Joint Checking", "Coastal Credit Union", .cash, 96_040),
      account(4, "Cash Envelope", "", .cash, 18_000),
      account(5, "Brokerage", "Northwind Brokerage", .investment, 3_418_822),
      account(6, "Rewards Visa", "First Harbor Bank", .credit, 64_210),
      account(7, "Auto Loan", "Coastal Credit Union", .credit, 1_120_000),
      account(8, "Summit Card", "Summit Card", .credit, 23_455)
    ]
  }()
}
