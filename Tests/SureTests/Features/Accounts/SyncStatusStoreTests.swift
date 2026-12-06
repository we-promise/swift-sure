import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Sync status store")
struct SyncStatusStoreTests {
  private static let now = Date(timeIntervalSince1970: 1_789_354_800)

  private static func sync(
    _ number: Int, _ status: SyncRecord.Status = .completed, name: String? = "First Harbor",
    isPart: Bool = false, hoursAgo: Double = 2, error: String? = nil
  ) -> SyncRecord {
    let at = now.addingTimeInterval(-hoursAgo * 3_600)
    return SyncRecord(
      id: BillFixture.id(800 + number), status: status, subjectName: name, isPart: isPart,
      createdAt: at, startedAt: at, finishedAt: status == .completed || status == .failed ? at : nil,
      errorMessage: error
    )
  }

  @Test("Loading shows ghosts, then the last sync and the recent ones without their parts")
  func loads() async {
    let latest = Self.sync(1, .syncing)
    let page = SyncHistoryPage(
      syncs: [latest, Self.sync(2, isPart: true), Self.sync(3, .failed, error: "Bank refused")], totalCount: 240
    )
    let client = SyncStatusClientFake(latest: [.success(latest)], recent: [.success(page)])
    let store = SyncStatusStore(client: client)
    var seen: [SyncStatusStore.State] = []
    client.beforeAnswer = { seen.append(store.state) }
    #expect(store.state == .idle)

    await store.load()

    #expect(seen == [.loading, .loading])
    #expect(store.state == .loaded(.init(latest: latest, recent: [latest, Self.sync(3, .failed, error: "Bank refused")], totalCount: 240)))
  }

  @Test("A server that has never synced is empty, not a failure")
  func empty() async {
    let client = SyncStatusClientFake(latest: [.success(nil)], recent: [.success(SyncHistoryPage(syncs: [], totalCount: 0))])
    let store = SyncStatusStore(client: client)
    await store.load()
    #expect(store.state == .loaded(.init(latest: nil, recent: [], totalCount: 0)))
  }

  @Test("A page of nothing but parts still lists them")
  func onlyParts() async {
    let parts = [Self.sync(1, isPart: true), Self.sync(2, isPart: true)]
    let client = SyncStatusClientFake(latest: [.success(parts[0])], recent: [.success(SyncHistoryPage(syncs: parts, totalCount: 2))])
    let store = SyncStatusStore(client: client)
    await store.load()
    #expect(store.state == .loaded(.init(latest: parts[0], recent: parts, totalCount: 2)))
  }

  @Test("A server without sync history, or a key that cannot read it, says so")
  func unavailable() async {
    for error in [SureAPIError.notFound, .forbidden] {
      let store = SyncStatusStore(client: SyncStatusClientFake(latest: [.failure(error)], recent: []))
      await store.load()
      #expect(store.state == .unavailable)
    }
  }

  @Test("A first load that fails says so, and a failed refresh keeps what is shown")
  func failures() async {
    let failing = SyncStatusStore(client: SyncStatusClientFake(
      latest: [.success(nil)], recent: [.failure(SureAPIError.decoding)]
    ))
    await failing.load()
    #expect(failing.state == .failed(DataFailure.malformed.localizedDescription))

    let page = SyncHistoryPage(syncs: [Self.sync(1)], totalCount: 1)
    let client = SyncStatusClientFake(
      latest: [.success(Self.sync(1)), .failure(URLError(.notConnectedToInternet))], recent: [.success(page)]
    )
    let store = SyncStatusStore(client: client)
    await store.load()
    await store.load()
    #expect(store.state == .loaded(.init(latest: Self.sync(1), recent: [Self.sync(1)], totalCount: 1)))
  }

  @Test("Resetting for a new session drops an answer still on its way")
  func resetDropsLateAnswer() async {
    let client = SyncStatusClientFake(latest: [.success(nil)], recent: [.success(SyncHistoryPage(syncs: [], totalCount: 0))])
    let store = SyncStatusStore(client: client)
    client.beforeAnswer = { store.reset() }
    await store.load()
    #expect(store.state == .idle)
  }

  @Test("Each sync state has its own words")
  func words() {
    #expect(SyncStatusText.title(for: Self.sync(1)) == "First Harbor")
    #expect(SyncStatusText.title(for: Self.sync(1, name: nil)) == "Sure")
    #expect(SyncStatusText.detail(for: Self.sync(1, .pending), now: Self.now) == "Waiting to start")
    #expect(SyncStatusText.detail(for: Self.sync(1, .syncing), now: Self.now) == "Syncing now")
    #expect(SyncStatusText.detail(for: Self.sync(1, .completed), now: Self.now) == "Finished \(Self.relative(hours: 2))")
    #expect(SyncStatusText.detail(for: Self.sync(1, .completed, hoursAgo: 0), now: Self.now) == "Finished just now")
    #expect(SyncStatusText.detail(for: Self.sync(1, .failed), now: Self.now) == "Failed \(Self.relative(hours: 2))")
    #expect(SyncStatusText.detail(for: Self.sync(1, .stale), now: Self.now)
      == "Stopped before it finished · started \(Self.relative(hours: 2))")
    #expect(Self.sync(1, .failed).needsAttention && Self.sync(1, .stale).needsAttention)
    #expect(!Self.sync(1, .completed).needsAttention)
    #expect(SyncStatusText.more(total: 100) == nil)
    #expect(SyncStatusText.more(total: 240) == "Sure has kept 240 syncs. Only the newest are listed.")
  }

  private static func relative(hours: Double) -> String {
    let formatter = RelativeDateTimeFormatter()
    formatter.dateTimeStyle = .named
    return formatter.localizedString(for: now.addingTimeInterval(-hours * 3_600), relativeTo: now)
  }
}

@MainActor
private final class SyncStatusClientFake: SyncStatusClient {
  var latest: [Result<SyncRecord?, any Error>]
  var recent: [Result<SyncHistoryPage, any Error>]
  var beforeAnswer: (() -> Void)?

  init(latest: [Result<SyncRecord?, any Error>], recent: [Result<SyncHistoryPage, any Error>]) {
    self.latest = latest
    self.recent = recent
  }

  func fetchLatestSync() async throws -> SyncRecord? {
    beforeAnswer?()
    return try latest.removeFirst().get()
  }

  func fetchRecentSyncs() async throws -> SyncHistoryPage {
    beforeAnswer?()
    return try recent.removeFirst().get()
  }
}
