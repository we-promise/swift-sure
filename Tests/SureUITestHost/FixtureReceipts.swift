import SwiftUI

/// Samples live in memory. Only the live preview supplies storage for real
/// scans and imports. Never send generated samples through the device model.
actor FixtureReceipts: ReceiptStorage, ReceiptReading {
  private var originals: [String: Data]
  private var items: [Receipt]
  private let reader = ReceiptReader()
  private let captures: ReceiptFiles?
  private var scanned: Set<Data> = []
  var nextNumber: Int { scanned.count + 1 }

  func recordScan(_ data: Data) { scanned.insert(data) }

  private let samples: [Data: ReceiptEvidence]

  init(date: Date, large: Bool = false, captures: ReceiptFiles? = nil) {
    self.captures = captures
    let catalog = [
      ("Blue Bottle Coffee", "$6.50"), ("North Park Deli", "$18.40"), ("Whole Foods", "$84.12"),
      ("Target", "$32.67"), ("Trader Joe’s", "$56.43"), ("Shell", "$47.80"),
      ("The Home Depot", "$126.98"), ("Philz Coffee", "$5.75"), ("Seaside Market", "$42.50"),
      ("Pharmacy", "$22.99"), ("Costco", "$172.53"), ("Netflix", "$15.49"),
      ("REI", "$116.24"), ("Blue Bottle Coffee", "$9.25"), ("Local Roots", "$27.53")
    ]
    var data: [String: Data] = [:]
    var records: [Receipt] = []
    var evidence: [Data: ReceiptEvidence] = [:]
    let count = large ? 1_284 : 1
    let images = catalog.prefix(large ? catalog.count : 1).map { merchant, price in
      let bytes = Self.image(merchant, price: price)
      evidence[bytes] = ReceiptEvidence(text: "\(merchant)\nTOTAL \(price)")
      return bytes
    }
    for index in 0..<count {
      let id = index == 0 ? "coffee" : "sample-\(index)"
      let image = images[index % images.count]
      let saved = date.addingTimeInterval(-Double(index) * 43_200)
      var receipt = Receipt(id: id, savedAt: saved, pages: 1, isPDF: false)
      if index >= 15 || [3, 6, 8].contains(index) {
        if index == 3, let link = ReceiptActivity(connectionID: "fixture", downloaded: { [] }).link(for: FixtureActivity.filedPurchase) {
          receipt.filing = link
        } else {
          receipt.filing = .filed
        }
        receipt.printed = evidence[image].map(ReceiptPrint.init)
      }
      records.append(receipt)
      data[id] = image
    }
    samples = evidence
    originals = data
    items = records
  }

  private static func image(_ merchant: String, price: String) -> Data {
    UIGraphicsImageRenderer(size: CGSize(width: 270, height: 350)).pngData { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 270, height: 350))
      let center = NSMutableParagraphStyle()
      center.alignment = .center
      (merchant as NSString).draw(in: CGRect(x: 5, y: 25, width: 260, height: 30), withAttributes: [
        .font: UIFont.systemFont(ofSize: 22, weight: .bold), .foregroundColor: UIColor.darkGray, .paragraphStyle: center
      ])
      let body = "--------------------\n\nPurchase    \(price)\n\n--------------------\nTOTAL       \(price)\n\n     Thank you!"
      (body as NSString).draw(at: CGPoint(x: 20, y: 69), withAttributes: [
        .font: UIFont.monospacedSystemFont(ofSize: 18, weight: .medium), .foregroundColor: UIColor.black
      ])
      UIColor.black.setFill()
      for x in stride(from: 40, to: 230, by: 8) {
        context.fill(CGRect(x: x, y: 282, width: 2 + x % 5, height: 36))
      }
    }
  }

  func list() async throws -> [Receipt] {
    guard let captures else { return items }
    return try await captures.list() + items
  }

  func original(for receipt: Receipt) async throws -> Data {
    if let bytes = originals[receipt.id] { return bytes }
    guard let captures else { throw ReceiptFailure.readFailed }
    return try await captures.original(for: receipt)
  }

  func save(_ data: Data, at date: Date) async throws -> Receipt {
    if let captures { return try await captures.save(data, at: date) }
    guard !originals.values.contains(data) else { throw ReceiptFailure.duplicate }
    let document = try ReceiptDocument(data)
    let item = Receipt(id: UUID().uuidString, savedAt: date, pages: document.pages, isPDF: document.isPDF)
    items.append(item)
    originals[item.id] = data
    return item
  }

  func update(_ receipt: Receipt) async throws {
    if let captures, originals[receipt.id] == nil { return try await captures.update(receipt) }
    items = items.map { $0.id == receipt.id ? receipt : $0 }
  }

  func delete(_ receipt: Receipt) async throws {
    if let captures, originals[receipt.id] == nil { return try await captures.delete(receipt) }
    originals[receipt.id] = nil
    items.removeAll { $0.id == receipt.id }
  }

  func read(_ url: URL) async throws -> Data { try await reader.read(url) }
  func preview(_ data: Data, page: Int, pixels: Int) async throws -> CGImage {
    try await reader.preview(data, page: page, pixels: pixels)
  }

  func evidence(_ data: Data) async throws -> ReceiptEvidence {
    if let sample = samples[data] { return sample }
    if captures != nil { return try await reader.evidence(data) }
    return ReceiptEvidence(text: scanned.contains(data) ? "Blue Bottle Coffee\nTOTAL $6.50" : "")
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
