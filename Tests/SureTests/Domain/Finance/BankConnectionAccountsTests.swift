import Foundation
import Testing
@testable import Sure

@Suite("Bank connection per account")
struct BankConnectionAccountsTests {
  private let checking = UUID(uuidString: "00000000-0000-4000-8000-00000000a001")!
  private let savings = UUID(uuidString: "00000000-0000-4000-8000-00000000a002")!
  private let cash = UUID(uuidString: "00000000-0000-4000-8000-00000000a003")!

  private func connection(
    _ name: String, ids: Set<UUID>?, synced: TimeInterval? = 0, pending: Bool = false
  ) -> BankConnection {
    BankConnection(
      id: UUID(), name: name, linkedAccountCount: ids?.count ?? 0,
      lastSyncedAt: synced.map { Date(timeIntervalSince1970: 1_789_000_000 + $0) }, health: .ok,
      accountIDs: ids, isPendingAccountSetup: pending
    )
  }

  @Test("Each account takes the connection that lists it; an account no connection lists takes none")
  func joinsByID() {
    let bank = connection("SimpleFIN", ids: [checking, savings])
    let result = BankConnectionAccounts.connections(for: [checking, savings, cash], from: [bank])
    #expect(result == [checking: bank, savings: bank])
  }

  @Test("IDs that are not in the account list are ignored")
  func ignoresUnknownIDs() {
    let bank = connection("Bank", ids: [checking, UUID()])
    #expect(BankConnectionAccounts.connections(for: [checking], from: [bank]).keys.sorted() == [checking])
  }

  @Test("A server that does not list account IDs dates no account")
  func olderServer() {
    let bank = connection("First Harbor Bank", ids: nil)
    #expect(BankConnectionAccounts.connections(for: [checking], from: [bank]).isEmpty)
  }

  @Test("A connection waiting for its accounts to be chosen dates nothing")
  func pendingSetup() {
    let bank = connection("Bank", ids: [checking], pending: true)
    #expect(BankConnectionAccounts.connections(for: [checking], from: [bank]).isEmpty)
  }

  @Test("Of several connections feeding one account, the latest finished sync wins, in either order")
  func latestSyncWins() {
    let older = connection("Older", ids: [checking], synced: 0)
    let newer = connection("Newer", ids: [checking], synced: 3_600)
    let never = connection("Never", ids: [checking], synced: nil)
    #expect(BankConnectionAccounts.connections(for: [checking], from: [older, newer, never])[checking] == newer)
    #expect(BankConnectionAccounts.connections(for: [checking], from: [never, newer, older])[checking] == newer)
    #expect(BankConnectionAccounts.connections(for: [checking], from: [never, older])[checking] == older)
  }
}
