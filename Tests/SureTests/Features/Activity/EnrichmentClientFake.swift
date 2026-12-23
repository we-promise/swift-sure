import Foundation
@testable import Sure

/// A Sure server's tags, merchants, categories and transfers, held in memory.
@MainActor
final class EnrichmentClientFake: TransactionEditingClient {
  var tags: [TransactionTag]
  var merchants: [TransactionMerchant] = []
  var categories: [TransactionCategory] = []
  var categoryReads = 0
  var beforeCategoryResponse: () async -> Void = {}
  var transfers: [MatchedTransfer] = []
  var rejected: [RejectedTransfer] = []
  var loadFailure: (any Error)?
  var writeFailure: (any Error)?
  /// What was written, in order.
  var writes: [String] = []

  init(tags: [TransactionTag] = []) { self.tags = tags }

  private func read<Value>(_ value: Value) throws -> Value {
    if let loadFailure { throw loadFailure }
    return value
  }

  private func write(_ what: String) throws {
    if let writeFailure { throw writeFailure }
    writes.append(what)
  }

  func fetchTags() async throws -> [TransactionTag] { try read(tags) }

  func createTag(name: String) async throws -> TransactionTag {
    try write("create tag \(name)")
    let tag = TransactionTag(id: BillFixture.id(650 + writes.count), name: name)
    tags.append(tag)
    return tag
  }

  func renameTag(id: UUID, name: String) async throws -> TransactionTag {
    try write("rename tag \(name)")
    return TransactionTag(id: id, name: name)
  }

  func deleteTag(id: UUID) async throws { try write("delete tag") }

  func fetchMerchants() async throws -> [TransactionMerchant] { try read(merchants) }
  func fetchTransfers() async throws -> [MatchedTransfer] { try read(transfers) }
  func fetchRejectedTransfers() async throws -> [RejectedTransfer] { try read(rejected) }
  func fetchCategories() async throws -> [TransactionCategory] {
    categoryReads += 1
    let response = categories
    await beforeCategoryResponse()
    return try read(response)
  }

  func createCategory(name: String) async throws -> TransactionCategory {
    try write("create category \(name)")
    return TransactionCategory(id: BillFixture.id(200 + writes.count), name: name)
  }

  func createTransaction(_ draft: TransactionDraft, accountID: UUID, externalID: UUID) async throws -> FinanceTransaction {
    try write("create transaction")
    return BillFixture.payment(9, day: draft.date.day)
  }

  func updateTransaction(id: UUID, _ changes: TransactionUpdate) async throws -> FinanceTransaction {
    try write("update transaction")
    return BillFixture.payment(9, day: changes.date?.day ?? 10)
  }

  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction {
    try write("set category")
    var transaction = BillFixture.payment(1, day: 10)
    transaction.detail.categoryID = categoryID
    return transaction
  }

  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction {
    try write("set tags \(tagIDs.count)")
    var transaction = BillFixture.payment(1, day: 10)
    transaction.detail.tagIDs = tagIDs
    transaction.detail.tags = tagIDs.map { id in tags.first { $0.id == id }?.name ?? "?" }
    return transaction
  }

  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction {
    try write("set merchant")
    var transaction = BillFixture.payment(1, day: 10)
    transaction.detail.merchantID = merchantID
    transaction.detail.merchantName = merchants.first { $0.id == merchantID }?.name
    return transaction
  }

  func deleteTransaction(id: UUID) async throws { try write("delete transaction") }
}
