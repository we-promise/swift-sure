import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Bank connections store")
struct BankConnectionsStoreTests {
  private static let now = Date(timeIntervalSince1970: 1_789_354_800)

  private static func connection(_ name: String, _ health: BankConnection.Health,
                                 syncedHoursAgo: Double? = 1) -> BankConnection {
    BankConnection(id: UUID(), name: name, linkedAccountCount: 2,
      lastSyncedAt: syncedHoursAgo.map { now.addingTimeInterval(-$0 * 3_600) }, health: health)
  }

  @Test("Connections that need attention come first, then by name")
  func order() async {
    let client = BankConnectionsClientFake(results: [.success([
      Self.connection("zeta", .ok), Self.connection("Alpha", .syncing),
      Self.connection("Mid", .failed), Self.connection("Beta", .needsReconnect)
    ])])
    let store = BankConnectionsStore(client: client)
    await store.load()
    #expect(store.connections.map(\.name) == ["Beta", "Mid", "Alpha", "zeta"])
  }

  @Test("A server without the list, or a key that cannot read it, hides it")
  func unavailable() async {
    for error in [SureAPIError.notFound, .forbidden] {
      let store = BankConnectionsStore(client: BankConnectionsClientFake(results: [.failure(error)]))
      await store.load()
      #expect(store.state == .unavailable)
    }
  }

  @Test("A failed refresh keeps the times already shown")
  func failedRefreshKeepsList() async {
    let first = [Self.connection("Bank", .ok)]
    let client = BankConnectionsClientFake(results: [.success(first), .failure(URLError(.notConnectedToInternet))])
    let store = BankConnectionsStore(client: client)
    await store.load()
    await store.load()
    #expect(store.state == .loaded(first))
  }

  @Test("A first load that fails says so")
  func firstLoadFails() async {
    let store = BankConnectionsStore(client: BankConnectionsClientFake(results: [.failure(SureAPIError.decoding)]))
    await store.load()
    #expect(store.state == .failed(DataFailure.malformed.localizedDescription))
  }

  @Test("Resetting for a new session drops an answer still on its way")
  func resetDropsLateAnswer() async {
    let client = BankConnectionsClientFake(results: [.success([Self.connection("Bank", .ok)])])
    let store = BankConnectionsStore(client: client)
    client.beforeAnswer = { store.reset() }
    await store.load()
    #expect(store.state == .idle)
  }

  @Test("Each state reads as one plain line")
  func statusText() {
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .ok, syncedHoursAgo: 2), now: Self.now)
      == "Synced \(Self.relative(hours: 2))")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .ok, syncedHoursAgo: 0), now: Self.now)
      == "Synced just now")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .ok, syncedHoursAgo: nil), now: Self.now)
      == "Not synced yet")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .syncing), now: Self.now) == "Syncing now")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .failed, syncedHoursAgo: 2), now: Self.now)
      == "Sync failed · last worked \(Self.relative(hours: 2))")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .failed, syncedHoursAgo: nil), now: Self.now)
      == "Last sync failed")
    #expect(BankConnectionStatusText.detail(for: Self.connection("A", .needsReconnect), now: Self.now)
      == "Sign in again in Sure on the web")
    #expect(BankConnectionStatusText.accounts(1) == "1 account")
    #expect(BankConnectionStatusText.accounts(3) == "3 accounts")
  }

  @Test("Beside an account the state is short")
  func shortStatusText() {
    #expect(BankConnectionStatusText.short(for: Self.connection("A", .ok, syncedHoursAgo: 2), now: Self.now)
      == "Synced \(Self.relative(hours: 2))")
    #expect(BankConnectionStatusText.short(for: Self.connection("A", .ok, syncedHoursAgo: nil), now: Self.now)
      == "Not synced yet")
    #expect(BankConnectionStatusText.short(for: Self.connection("A", .syncing), now: Self.now) == "Syncing now")
    #expect(BankConnectionStatusText.short(for: Self.connection("A", .failed), now: Self.now) == "Sync failed")
    #expect(BankConnectionStatusText.short(for: Self.connection("A", .needsReconnect), now: Self.now)
      == "Sign in again")
  }

  private static func relative(hours: Double) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    return formatter.localizedString(for: now.addingTimeInterval(-hours * 3_600), relativeTo: now)
  }
}

@MainActor
private final class BankConnectionsClientFake: BankConnectionsClient {
  var results: [Result<[BankConnection], any Error>]
  var beforeAnswer: (() -> Void)?

  init(results: [Result<[BankConnection], any Error>]) { self.results = results }

  func fetchBankConnections() async throws -> [BankConnection] {
    beforeAnswer?()
    return try results.removeFirst().get()
  }
}
