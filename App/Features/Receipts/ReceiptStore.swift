import CryptoKit
import SwiftUI

extension EnvironmentValues {
  @Entry var receiptStore: ReceiptStore?
  @Entry var receiptActivity: ReceiptActivity?
}

/// Only a one-way reference survives in the local document. A new connection
/// cannot inherit a link even if a demo server reuses the transaction ID.
struct ReceiptActivity {
  let connectionID: String
  let downloaded: @MainActor () async -> [FinanceTransaction]

  func link(for transaction: FinanceTransaction) -> Receipt.Filing? {
    guard !connectionID.isEmpty, transaction.detail.source == .sure else { return nil }
    let reference = Data("\(connectionID)/\(transaction.id.uuidString)".utf8)
    return .linked(Data(SHA256.hash(data: reference)).base64EncodedString())
  }
}

@MainActor
@Observable
final class ReceiptStore {
  private let storage: any ReceiptStorage
  private let now: () -> Date
  let reader: any ReceiptReading

  private(set) var receipts: [Receipt] = []
  private(set) var loaded = false
  private(set) var loadFailed = false
  private(set) var isSaving = false
  private var revision = 0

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

  func file(_ receipt: Receipt, as filing: Receipt.Filing) async throws {
    var updated = receipt
    updated.filing = filing
    try await storage.update(updated)
    revision += 1
    if let index = receipts.firstIndex(where: { $0.id == receipt.id }) { receipts[index] = updated }
  }

  func delete(_ receipt: Receipt) async throws {
    try await storage.delete(receipt)
    revision += 1
    receipts.removeAll { $0.id == receipt.id }
  }

  func preview(_ receipt: Receipt, page: Int, pixels: Int) async throws -> CGImage {
    let data = try await storage.original(for: receipt)
    return try await reader.preview(data, page: page, pixels: pixels)
  }

  func suggestions(for receipt: Receipt, from expenses: [FinanceTransaction]) async throws -> [FinanceTransaction] {
    guard !expenses.isEmpty else { return [] }
    let data = try await storage.original(for: receipt)
    let evidence = try await reader.evidence(data)
    return await evidence.suggestions(in: expenses)
  }
}
