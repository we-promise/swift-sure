import Foundation
import Observation

/// The whole-month figures of the current budget, read live from Sure. They
/// add to the Plan tab, which already says when the budget itself cannot be
/// read, so a failure here shows nothing instead of a second error.
@MainActor
@Observable
final class BudgetOverviewStore {
  private(set) var overview: BudgetOverview?

  private let client: any BudgetOverviewClient
  private var generation = 0

  init(client: any BudgetOverviewClient) {
    self.client = client
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    overview = nil
  }

  func load() async {
    let request = generation
    do {
      let overview = try await client.fetchBudgetOverview()
      guard request == generation else { return }
      self.overview = overview
    } catch {
      guard request == generation else { return }
      // Figures already shown stay while Sure cannot be reached or the read
      // was cancelled; any other failure means they can no longer be trusted.
      let failure = DataFailure(error)
      if failure != .cancelled, failure != .offline { overview = nil }
    }
  }
}
