import Foundation
import Observation

/// One review for the whole app. Keep OCR in memory while the receipt is
/// open so a refresh can compare new charges without rereading the image.
@MainActor
@Observable
final class ReceiptReview {
  private(set) var expenses: [FinanceTransaction] = []
  private(set) var matches: [Receipt.ID: [FinanceTransaction]] = [:]
  private(set) var failures: Set<Receipt.ID> = []
  private(set) var printed: [Receipt.ID: ReceiptPrint] = [:]
  private(set) var linked: [String: FinanceTransaction] = [:]
  private var evidence: [Receipt.ID: ReceiptEvidence] = [:]
  private var identity: String?
  private var generation = 0

  func source(for id: Receipt.ID) -> ReceiptEvidence.Source? { evidence[id]?.source }

  /// A refresh can replace a charge or switch connections while the picker is open.
  func currentLink(for charge: FinanceTransaction, activity: ReceiptActivity) -> Receipt.Filing? {
    guard identity == activity.connectionID, let key = activity.reference(for: charge),
          linked[key] == charge else { return nil }
    return .linked(key)
  }

  func forget(_ id: Receipt.ID, keepReading: Bool = false) {
    generation += 1
    matches[id] = nil
    if keepReading { return }
    printed[id] = nil
    evidence[id] = nil
    failures.remove(id)
  }

  func load(_ receipts: [Receipt], store: ReceiptStore, activity: ReceiptActivity?) async {
    generation += 1
    let request = generation
    if identity != activity?.connectionID || receipts.isEmpty {
      identity = activity?.connectionID
      expenses.removeAll()
      linked.removeAll()
      matches.removeAll()
      failures.removeAll()
    }
    guard !receipts.isEmpty else { return }
    let current = await activity?.downloaded() ?? []
    guard !Task.isCancelled, generation == request else { return }
    let charges = current.filter { $0.detail.source == .sure && $0.kind == .expense }
      .sorted { $0.date > $1.date }
    if charges != expenses {
      expenses = charges
      linked = Dictionary(charges.compactMap { charge in
        activity?.reference(for: charge).map { ($0, charge) }
      }, uniquingKeysWith: { first, _ in first })
      matches.removeAll()
    }
    for receipt in receipts where receipt.filing == .inbox && matches[receipt.id] == nil {
      guard !Task.isCancelled, generation == request else { return }
      do {
        let reading: ReceiptEvidence
        if let cached = evidence[receipt.id] {
          reading = cached
        } else {
          reading = try await store.evidence(for: receipt)
          guard !Task.isCancelled, generation == request else { return }
          evidence[receipt.id] = reading
          printed[receipt.id] = ReceiptPrint(evidence: reading)
        }
        let candidates = await reading.suggestions(in: charges)
        guard !Task.isCancelled, generation == request else { return }
        failures.remove(receipt.id)
        matches[receipt.id] = candidates.filter { charge in
          guard let key = activity?.reference(for: charge) else { return false }
          return receipt.dismissedLinks?.contains(key) != true
        }
      } catch {
        guard !Task.isCancelled, generation == request else { return }
        failures.insert(receipt.id)
      }
    }
  }
}
