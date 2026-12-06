import Foundation
import Observation

/// The transfers Sure has matched and the pairs someone has turned down.
/// Read only.
@MainActor
@Observable
final class TransfersStore {
  struct Snapshot: Equatable {
    /// Newest first.
    var matched: [MatchedTransfer]
    var rejected: [RejectedTransfer]

    var pending: [MatchedTransfer] { matched.filter { $0.status == .pending } }
    var confirmed: [MatchedTransfer] { matched.filter { $0.status == .confirmed } }
    var isEmpty: Bool { matched.isEmpty && rejected.isEmpty }
  }

  enum State: Equatable {
    case idle
    case loading
    case loaded(Snapshot)
    case failed(String)
  }

  private(set) var state: State = .idle
  private let client: any TransfersClient
  private var generation = 0

  init(client: any TransfersClient) {
    self.client = client
  }

  var snapshot: Snapshot? {
    if case .loaded(let snapshot) = state { return snapshot }
    return nil
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
  }

  func load() async {
    let request = generation
    let previous = snapshot
    if previous == nil { state = .loading }
    do {
      let matched = try await client.fetchTransfers()
      let rejected = try await client.fetchRejectedTransfers()
      guard request == generation else { return }
      state = .loaded(Snapshot(
        matched: matched.sorted { $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date > $1.date },
        rejected: rejected.sorted {
          $0.outflow.date == $1.outflow.date ? $0.id.uuidString < $1.id.uuidString : $0.outflow.date > $1.outflow.date
        }
      ))
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      if failure == .cancelled {
        if previous == nil { state = .idle }
      } else if previous == nil {
        // A failed refresh keeps what is already shown.
        state = .failed(failure == .authorization
          ? String(localized: "This sign-in can’t read transfers.")
          : failure.localizedDescription)
      }
    }
  }
}
