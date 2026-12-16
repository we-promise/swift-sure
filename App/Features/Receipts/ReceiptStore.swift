import CryptoKit
import SwiftUI

extension EnvironmentValues {
  @Entry var receiptStore: ReceiptStore?
  @Entry var receiptActivity: ReceiptActivity?
  @Entry var receiptAccountKinds: [UUID: AccountKind] = [:]
}

/// Only a one-way reference survives in the local document. A new connection
/// cannot inherit a link even if a demo server reuses the transaction ID.
struct ReceiptActivity {
  let connectionID: String
  let downloaded: @MainActor () async -> [FinanceTransaction]

  func link(for transaction: FinanceTransaction) -> Receipt.Filing? {
    reference(for: transaction).map(Receipt.Filing.linked)
  }

  func reference(for transaction: FinanceTransaction) -> String? {
    guard !connectionID.isEmpty, transaction.detail.source == .sure else { return nil }
    let reference = Data("\(connectionID)/\(transaction.id.uuidString)".utf8)
    return Data(SHA256.hash(data: reference)).base64EncodedString()
  }
}

@MainActor
@Observable
final class ReceiptStore {
  private let storage: any ReceiptStorage
  private let now: () -> Date
  var currentDate: Date { now() }
  let reader: any ReceiptReading

  private(set) var receipts: [Receipt] = []
  private(set) var loaded = false
  private(set) var loadFailed = false
  private(set) var isSaving = false
  private(set) var revision = 0
  let review = ReceiptReview()
  private var priority: Receipt.ID?

  /// Give a receipt opened during an initial scan the next turn.
  func prioritize(_ id: Receipt.ID) {
    guard review.matches[id] == nil, review.failures.contains(id) == false,
          receipts.first(where: { $0.id == id })?.filing == .inbox else { return }
    priority = id
    refreshMatches()
  }

  func match(_ activity: ReceiptActivity?) async {
    await load()
    guard !Task.isCancelled else { return }
    var queue = receipts
    if let priority, let index = queue.firstIndex(where: { $0.id == priority }) {
      queue.swapAt(0, index)
    }
    priority = nil
    await review.load(queue, store: self, activity: activity)
  }

  var reviewCount: Int { review.matches.values.count { !$0.isEmpty } }

  func refreshMatches() { revision += 1 }

  init(storage: any ReceiptStorage, reader: any ReceiptReading, now: @escaping () -> Date) {
    self.storage = storage
    self.reader = reader
    self.now = now
  }

  var inbox: [Receipt] { receipts.filter { $0.filing == .inbox } }
  var filed: [Receipt] { receipts.filter { $0.filing != .inbox } }

  func load() async {
    guard !loaded else { return }
    let start = revision
    loadFailed = false
    do {
      let saved = try await storage.list()
      guard revision == start, !loaded else { return }
      receipts = saved.sorted { $0.savedAt > $1.savedAt }
      loaded = true
    } catch {
      if revision == start && !loaded { loadFailed = true }
    }
  }

  @discardableResult
  func save(_ data: Data) async throws -> Receipt {
    guard !isSaving else { throw ReceiptFailure.readFailed }
    isSaving = true
    defer { isSaving = false }
    let saved = try await storage.save(data, at: now())
    revision += 1
    if loaded {
      receipts.removeAll { $0.id == saved.id }
      receipts.insert(saved, at: 0)
    } else {
      await load()
    }
    return saved
  }

  func dismissSuggestions(_ receipt: Receipt, activity: ReceiptActivity) async throws {
    let links = (review.matches[receipt.id] ?? []).compactMap { activity.reference(for: $0) }
    guard !links.isEmpty else { return }
    var updated = receipt
    updated.dismissedLinks = (receipt.dismissedLinks ?? []).union(links)
    try await file(updated, as: .inbox)
  }

  func file(_ receipt: Receipt, as filing: Receipt.Filing) async throws {
    var updated = receipt
    updated.filing = filing
    updated.printed = review.printed[receipt.id] ?? receipt.printed
    if filing != .inbox { updated.dismissedLinks = nil }
    try await storage.update(updated)
    review.forget(receipt.id, keepReading: filing == .inbox)
    revision += 1
    if let index = receipts.firstIndex(where: { $0.id == receipt.id }) { receipts[index] = updated }
  }

  func delete(_ receipt: Receipt) async throws {
    try await storage.delete(receipt)
    review.forget(receipt.id)
    revision += 1
    receipts.removeAll { $0.id == receipt.id }
  }

  func preview(_ receipt: Receipt, page: Int, pixels: Int) async throws -> CGImage {
    let data = try await storage.original(for: receipt)
    return try await reader.preview(data, page: page, pixels: pixels)
  }

  func evidence(for receipt: Receipt) async throws -> ReceiptEvidence {
    let data = try await storage.original(for: receipt)
    try Task.checkCancellation()
    return try await reader.evidence(data)
  }
}
