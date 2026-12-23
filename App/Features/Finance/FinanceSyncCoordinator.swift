import Observation

@MainActor
@Observable
final class FinanceSyncCoordinator {
  typealias Operation = @MainActor () async -> Void
  private(set) var isLoading = false
  private var active: Task<Void, Never>?
  private var followUp: [Operation]?
  private var generation = 0

  /// Ordinary refreshes join the current read. A post-write refresh needs
  /// a full pass that starts after the write. A burst needs only one such pass.
  func refresh(_ operations: [Operation], coalesceIfBusy: Bool = false) async {
    guard !Task.isCancelled else { return }
    if let active {
      if !coalesceIfBusy { followUp = operations }
      await active.value
      return
    }
    generation &+= 1
    let request = generation
    isLoading = true
    let task = Task { @MainActor in
      var next: [Operation]? = operations
      while let batch = next, request == generation, !Task.isCancelled {
        await withTaskGroup(of: Void.self) { group in
          for operation in batch {
            group.addTask { if !Task.isCancelled { await operation() } }
          }
        }
        guard request == generation else { return }
        next = followUp
        followUp = nil
      }
      if generation == request {
        active = nil
        isLoading = false
      }
    }
    active = task
    // A view disappearing must not cancel a refresh shared with other screens.
    await task.value
  }

  func cancel() {
    generation &+= 1
    followUp = nil
    active?.cancel()
    active = nil
    isLoading = false
  }
}
