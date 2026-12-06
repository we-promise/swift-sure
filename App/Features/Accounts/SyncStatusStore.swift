import Foundation
import Observation

/// When Sure last fetched fresh data and how its recent syncs went. Read
/// live: a downloaded copy could show a failed sync as fine.
@MainActor
@Observable
final class SyncStatusStore {
  struct Snapshot: Equatable {
    var latest: SyncRecord?
    /// Newest first. Syncs that are part of another are left out when the
    /// one that started them is listed.
    var recent: [SyncRecord]
    /// How many syncs Sure has kept in all.
    var totalCount: Int
  }

  enum State: Equatable {
    case idle
    case loading
    case loaded(Snapshot)
    /// The server has no sync history, or these credentials cannot read it.
    case unavailable
    case failed(String)
  }

  private(set) var state: State = .idle
  private let client: any SyncStatusClient
  private var generation = 0

  init(client: any SyncStatusClient) {
    self.client = client
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
  }

  func load() async {
    let request = generation
    let hadSnapshot = if case .loaded = state { true } else { false }
    if !hadSnapshot { state = .loading }
    do {
      let newest = try await client.fetchLatestSync()
      let history = try await client.fetchRecentSyncs()
      guard request == generation else { return }
      let whole = history.syncs.filter { !$0.isPart }
      state = .loaded(Snapshot(
        latest: newest, recent: whole.isEmpty ? history.syncs : whole, totalCount: history.totalCount
      ))
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      switch failure {
      case .cancelled:
        if !hadSnapshot { state = .idle }
      case .unavailable, .authorization:
        state = .unavailable
      default:
        // A failed refresh keeps what is shown; every line carries its own time.
        if !hadSnapshot { state = .failed(failure.localizedDescription) }
      }
    }
  }
}
