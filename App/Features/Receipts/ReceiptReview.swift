import Foundation
import Observation

/// One review per navigation stack. Only the local original and the filing
/// decision go to disk. Refresh suggestions when the downloaded expenses change.
@MainActor
@Observable
final class ReceiptReview {
  private(set) var expenses: [FinanceTransaction] = []
  private(set) var matches: [Receipt.ID: [FinanceTransaction]] = [:]
  private(set) var failures: Set<Receipt.ID> = []
  private var identity: String?

  func load(_ receipts: [Receipt], store: ReceiptStore, activity: ReceiptActivity?) async {
    guard let activity else { return }
    let current = await activity.downloaded()
    guard !Task.isCancelled else { return }
    let charges = current.filter { $0.detail.source == .sure && $0.kind == .expense }
      .sorted { $0.date > $1.date }
    if identity != activity.connectionID || charges != expenses {
      identity = activity.connectionID
      expenses = charges
      matches.removeAll()
      failures.removeAll()
    }
    // Process one document at a time. Opening a receipt prioritizes that one
    // when SwiftUI cancels the inbox task.
    for receipt in receipts where receipt.filing == .inbox && matches[receipt.id] == nil {
      guard !Task.isCancelled else { return }
      do {
        let suggestions = try await store.suggestions(for: receipt, from: charges)
        guard !Task.isCancelled else { return }
        failures.remove(receipt.id)
        matches[receipt.id] = suggestions
      } catch {
        if !Task.isCancelled { failures.insert(receipt.id) }
      }
    }
  }
}
