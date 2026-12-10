import Foundation

/// Bank connections in each sync state, timed against the clock the row reads.
struct FixtureBankConnections: BankConnectionsClient {
  func fetchBankConnections() async throws -> [BankConnection] {
    let now = Date.now
    return [
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c001")!, name: "First Harbor Bank",
        linkedAccountCount: 3, lastSyncedAt: now.addingTimeInterval(-2 * 3_600), health: .ok,
        accountIDs: [Self.account(1), Self.account(2), Self.account(6)]),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c002")!, name: "Northwind Brokerage",
        linkedAccountCount: 1, lastSyncedAt: now.addingTimeInterval(-26 * 3_600), health: .syncing,
        accountIDs: [Self.account(5)]),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c003")!, name: "Coastal Credit Union",
        linkedAccountCount: 2, lastSyncedAt: now.addingTimeInterval(-3 * 86_400), health: .failed,
        accountIDs: [Self.account(3), Self.account(7)]),
      BankConnection(id: UUID(uuidString: "00000000-0000-4000-8000-00000000c004")!, name: "Summit Card",
        linkedAccountCount: 1, lastSyncedAt: now.addingTimeInterval(-9 * 86_400), health: .needsReconnect,
        accountIDs: [Self.account(8)])
    ]
  }

  private static func account(_ number: Int) -> UUID {
    UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", 900 + number))!
  }

  /// The accounts the connections above feed, and one entered by hand that
  /// none of them lists.
  static let accounts: [FinanceAccount] = {
    let usd = CurrencyCode("USD")!
    func make(_ number: Int, _ name: String, _ institution: String, _ kind: AccountKind, _ cents: Int64) -> FinanceAccount {
      FinanceAccount(id: account(number), name: name, institution: institution, kind: kind,
        balance: Money(minorUnits: cents, currency: usd), tintName: "blue", isLiability: kind == .credit)
    }
    return [
      make(1, "Everyday Checking", "First Harbor Bank", .cash, 482_315),
      make(2, "High-Yield Savings", "First Harbor Bank", .cash, 1_250_000),
      make(3, "Joint Checking", "Coastal Credit Union", .cash, 96_040),
      make(4, "Cash Envelope", "", .cash, 18_000),
      make(5, "Brokerage", "Northwind Brokerage", .investment, 3_418_822),
      make(6, "Rewards Visa", "First Harbor Bank", .credit, 64_210),
      make(7, "Auto Loan", "Coastal Credit Union", .credit, 1_120_000),
      make(8, "Summit Card", "Summit Card", .credit, 23_455)
    ]
  }()
}
