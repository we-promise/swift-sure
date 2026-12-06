import Foundation
import Observation

/// When each of Sure's bank connections last synced, for the Accounts screen.
@MainActor
@Observable
final class BankConnectionsStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded([BankConnection])
    /// The server has no such list, or these credentials cannot read it.
    case unavailable
    case failed(String)
  }

  private(set) var state: State = .idle
  private let client: any BankConnectionsClient
  private var generation = 0

  init(client: any BankConnectionsClient) {
    self.client = client
  }

  var connections: [BankConnection] {
    if case .loaded(let connections) = state { return connections }
    return []
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
  }

  func load() async {
    let request = generation
    let previous: [BankConnection]? = if case .loaded(let list) = state { list } else { nil }
    if previous == nil { state = .loading }
    do {
      let connections = try await client.fetchBankConnections()
      guard request == generation else { return }
      // Ones that need attention first, then by name.
      state = .loaded(connections.sorted {
        ($0.needsAttention ? 0 : 1, $0.name.lowercased()) < ($1.needsAttention ? 0 : 1, $1.name.lowercased())
      })
    } catch {
      guard request == generation else { return }
      let failure = DataFailure(error)
      switch failure {
      case .cancelled:
        if previous == nil { state = .idle }
      case .unavailable, .authorization:
        state = .unavailable
      default:
        // A failed refresh keeps the times already shown; they are absolute.
        if previous == nil { state = .failed(failure.localizedDescription) }
      }
    }
  }
}

extension BankConnection {
  var needsAttention: Bool { health == .failed || health == .needsReconnect }
}
