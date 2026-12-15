import SwiftUI

/// A receipt and its text live in memory. No camera, real model or disk
/// library is needed to exercise review and filing.
actor FixtureReceipts: ReceiptStorage, ReceiptReading {
  private var originals: [String: Data]
  private var items: [Receipt]
  private let reader = ReceiptReader()
  private var scanned: Set<Data> = []
  var nextNumber: Int { scanned.count + 1 }

  func recordScan(_ data: Data) { scanned.insert(data) }

  init(date: Date) {
    let sample = UIGraphicsImageRenderer(size: CGSize(width: 270, height: 350)).pngData { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 270, height: 350))
      let body = "Blue Bottle Coffee\n\nFeb 15, 2024\n\nCappuccino      $6.50\n\n--------------------\nTOTAL           $6.50\n\nThank you!"
      (body as NSString).draw(at: CGPoint(x: 20, y: 30), withAttributes: [
        .font: UIFont.monospacedSystemFont(ofSize: 17, weight: .medium), .foregroundColor: UIColor.black
      ])
    }
    originals = ["coffee": sample]
    items = [Receipt(id: "coffee", savedAt: date, pages: 1, isPDF: false)]
  }

  func list() -> [Receipt] { items }

  func original(for receipt: Receipt) throws -> Data {
    guard let bytes = originals[receipt.id] else { throw ReceiptFailure.readFailed }
    return bytes
  }

  func save(_ data: Data, at date: Date) throws -> Receipt {
    guard !originals.values.contains(data) else { throw ReceiptFailure.duplicate }
    let document = try ReceiptDocument(data)
    let item = Receipt(id: UUID().uuidString, savedAt: date, pages: document.pages, isPDF: document.isPDF)
    items.append(item)
    originals[item.id] = data
    return item
  }

  func update(_ receipt: Receipt) {
    items = items.map { $0.id == receipt.id ? receipt : $0 }
  }

  func delete(_ receipt: Receipt) {
    originals[receipt.id] = nil
    items.removeAll { $0.id == receipt.id }
  }

  func read(_ url: URL) async throws -> Data { try await reader.read(url) }
  func preview(_ data: Data, page: Int, pixels: Int) async throws -> CGImage {
    try await reader.preview(data, page: page, pixels: pixels)
  }

  func evidence(_ data: Data) -> ReceiptEvidence {
    ReceiptEvidence(text: originals["coffee"] == data || scanned.contains(data) ? "Blue Bottle Coffee\nTOTAL $6.50" : "")
  }
}

struct FixtureReceiptEditing: TransactionEditingClient {
  func fetchTags() async throws -> [TransactionTag] { [] }
  func fetchCategories() async throws -> [TransactionCategory] { [] }
  func fetchMerchants() async throws -> [TransactionMerchant] { [] }
  func fetchTransfers() async throws -> [MatchedTransfer] { [] }
  func fetchRejectedTransfers() async throws -> [RejectedTransfer] { [] }
  func createTag(name: String) async throws -> TransactionTag { throw Failure.unsupported }
  func renameTag(id: UUID, name: String) async throws -> TransactionTag { throw Failure.unsupported }
  func deleteTag(id: UUID) async throws { throw Failure.unsupported }
  func createCategory(name: String) async throws -> TransactionCategory { throw Failure.unsupported }
  func createTransaction(_ draft: TransactionDraft, accountID: UUID) async throws -> FinanceTransaction { throw Failure.unsupported }
  func updateTransaction(id: UUID, _ draft: TransactionDraft) async throws -> FinanceTransaction { throw Failure.unsupported }
  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction { throw Failure.unsupported }
  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction { throw Failure.unsupported }
  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction { throw Failure.unsupported }
  func deleteTransaction(id: UUID) async throws { throw Failure.unsupported }
  private enum Failure: Error { case unsupported }
}
