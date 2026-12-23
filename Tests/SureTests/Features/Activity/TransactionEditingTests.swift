import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Transaction editing")
struct TransactionEditingTests {
  private let now = BillFixture.now

  @Test("Amounts are read with either decimal separator, and only above zero")
  func amounts() {
    #expect(AmountParser.parse("12.50") == Decimal(string: "12.5"))
    #expect(AmountParser.parse("12,50") == Decimal(string: "12.5"))
    #expect(AmountParser.parse(" 7 ") == 7)
    #expect(AmountParser.parse("1,234.56", locale: Locale(identifier: "en_US")) == Decimal(string: "1234.56"))
    for text in ["", "0", "-5", "abc", "1.2.3x"] { #expect(AmountParser.parse(text) == nil) }
  }

  @Test("Open lists follow a save and a delete without loading again")
  func listsFollow() async {
    let first = BillFixture.payment(1, day: 10)
    let client = HistoryFake(transactions: [first])
    let factory = TransactionHistoryStoreFactory(client: client, calendar: BillFixture.calendar, now: { now })
    let all = factory.makeStore(for: .allActivity)
    let other = factory.makeStore(for: .account(id: BillFixture.id(999), name: "Other"))
    await all.load()
    await other.load()
    #expect(client.requestCount == 2)

    var edited = first
    edited.merchant = "Renamed"
    factory.apply(.saved(edited))
    let added = BillFixture.payment(2, day: 14)
    factory.apply(.saved(added))
    #expect(all.transactions.map(\.id) == [added.id, first.id])
    #expect(all.transactions.last?.merchant == "Renamed")
    // Another account's list takes neither.
    #expect(other.transactions.isEmpty)

    // Moved out of the 31 days on show: it leaves the list.
    var old = added
    old.date = try! LocalDate(year: 2026, month: 5, day: 1)
    factory.apply(.saved(old))
    factory.apply(.deleted(first.id))
    #expect(all.transactions.isEmpty)
    #expect(client.requestCount == 2)
  }

  @Test("A write tells the app what changed; a refused one says why and changes nothing")
  func store() async throws {
    let client = EditingFake()
    var changes: [TransactionChange] = []
    let store = TransactionEditingStore(client: client, accounts: { [] }, didChange: { changes.append($0) })
    let transaction = BillFixture.payment(1, day: 10)
    let dining = TransactionCategory(id: BillFixture.id(50), name: "Dining")

    await store.loadCategories()
    #expect(store.categories.map(\.name) == ["Dining", "rent"])
    let moved = try await store.setCategory(dining, for: transaction)
    #expect(moved.detail.categoryID == dining.id)
    // Already there: nothing is sent.
    _ = try await store.setCategory(dining, for: moved)
    try await store.delete(id: transaction.id)
    #expect(changes == [.saved(moved), .deleted(transaction.id)])
    #expect(client.writes == 2)

    client.failure = SureAPIError.forbidden
    do {
      try await store.delete(id: transaction.id)
      Issue.record("Expected a failure")
    } catch let failure as TransactionEditingFailure {
      #expect(failure.message.contains("only read"))
    }
    #expect(changes.count == 2)
  }
}

@MainActor
private final class HistoryFake: TransactionHistoryClient {
  var transactions: [FinanceTransaction]
  var requestCount = 0
  init(transactions: [FinanceTransaction]) { self.transactions = transactions }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    requestCount += 1
    return transactions.filter { request.accountID == nil || $0.accountID == request.accountID }
  }
}

@MainActor
private final class EditingFake: TransactionEditingClient {
  var failure: (any Error)?
  var writes = 0

  func fetchCategories() async throws -> [TransactionCategory] {
    [TransactionCategory(id: BillFixture.id(51), name: "rent"), TransactionCategory(id: BillFixture.id(50), name: "Dining")]
  }

  func createTransaction(_ draft: TransactionDraft, accountID: UUID, externalID: UUID) async throws -> FinanceTransaction {
    try write()
    return BillFixture.payment(9, day: draft.date.day)
  }

  func updateTransaction(id: UUID, _ changes: TransactionUpdate) async throws -> FinanceTransaction {
    try write()
    return BillFixture.payment(9, day: changes.date?.day ?? 10)
  }

  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction {
    try write()
    var transaction = BillFixture.payment(1, day: 10)
    transaction.detail.categoryID = categoryID
    return transaction
  }

  func deleteTransaction(id: UUID) async throws { try write() }

  // Tags, merchants, new categories and transfers have their own tests.
  func createCategory(name: String) async throws -> TransactionCategory { throw DataFailure.unavailable }
  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction { throw DataFailure.unavailable }
  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction { throw DataFailure.unavailable }
  func fetchTags() async throws -> [TransactionTag] { [] }
  func createTag(name: String) async throws -> TransactionTag { throw DataFailure.unavailable }
  func renameTag(id: UUID, name: String) async throws -> TransactionTag { throw DataFailure.unavailable }
  func deleteTag(id: UUID) async throws { throw DataFailure.unavailable }
  func fetchMerchants() async throws -> [TransactionMerchant] { [] }
  func fetchTransfers() async throws -> [MatchedTransfer] { [] }
  func fetchRejectedTransfers() async throws -> [RejectedTransfer] { [] }

  private func write() throws {
    if let failure { throw failure }
    writes += 1
  }
}
