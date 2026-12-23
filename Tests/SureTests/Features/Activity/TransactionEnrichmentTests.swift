import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Tags, merchants and new categories on a transaction")
struct TransactionEnrichmentTests {
  private let work = TransactionTag(id: BillFixture.id(601), name: "Work")
  private let trip = TransactionTag(id: BillFixture.id(602), name: "Trip")
  private let cafe = TransactionMerchant(id: BillFixture.id(501), name: "Blue Bottle")

  private func makeStore(_ client: EnrichmentClientFake) -> (TransactionEditingStore, () -> [TransactionChange]) {
    var changes: [TransactionChange] = []
    let store = TransactionEditingStore(client: client, accounts: { [] }, didChange: { changes.append($0) })
    return (store, { changes })
  }

  @Test("Merchants load by name, and a failed load leaves the list as it was")
  func merchants() async {
    let client = EnrichmentClientFake()
    client.merchants = [TransactionMerchant(id: BillFixture.id(502), name: "zoo"), cafe]
    let (store, _) = makeStore(client)
    #expect(store.merchants.isEmpty)

    await store.loadMerchants()
    #expect(store.merchants.map(\.name) == ["Blue Bottle", "zoo"])
    client.loadFailure = DataFailure.server
    await store.loadMerchants()
    #expect(store.merchants.count == 2)
  }

  @Test("No merchants on the server is an empty list")
  func noMerchants() async {
    let (store, _) = makeStore(EnrichmentClientFake())
    await store.loadMerchants()
    #expect(store.merchants.isEmpty)
  }

  @Test("Concurrent transaction groups share one category request")
  func concurrentCategoryReads() async {
    let client = EnrichmentClientFake()
    client.categories = [TransactionCategory(id: BillFixture.id(50), name: "Rent")]
    let (store, _) = makeStore(client)
    let (starts, started) = AsyncStream<Void>.makeStream()
    let (responses, release) = AsyncStream<Void>.makeStream()
    let gate = Task { for await _ in responses {} }
    client.beforeCategoryResponse = { await gate.value }

    let groups = (0..<12).map { _ in
      Task { @MainActor in
        started.yield()
        await store.loadCategories()
        return store.categories
      }
    }
    for await _ in starts.prefix(groups.count) {}
    release.finish()
    for group in groups {
      #expect(await group.value == client.categories)
    }
    #expect(client.categoryReads == 1)
  }

  @Test("A failed category read allows a retry")
  func retryCategories() async {
    let client = EnrichmentClientFake()
    let (store, _) = makeStore(client)
    client.loadFailure = DataFailure.server
    await store.loadCategories()
    #expect(store.categories.isEmpty)
    client.loadFailure = nil
    client.categories = [TransactionCategory(id: BillFixture.id(50), name: "Rent")]
    await store.loadCategories()
    #expect(store.categories == client.categories)
    #expect(client.categoryReads == 2)
  }

  @Test("A late list cannot remove a category that Sure just created")
  func createDuringRead() async {
    let client = EnrichmentClientFake()
    client.categories = [TransactionCategory(id: BillFixture.id(50), name: "Rent")]
    let (store, _) = makeStore(client)
    client.beforeCategoryResponse = { [weak store] in
      _ = try? await store?.createCategory(name: "Pets")
    }
    await store.loadCategories()
    #expect(store.categories.map(\.name) == ["Pets", "Rent"])
  }

  @Test("A connection change discards a late category list and allows a new read")
  func categoriesAfterConnectionChange() async {
    let client = EnrichmentClientFake()
    let (store, _) = makeStore(client)
    let lifecycle = ApplicationConnectionLifecycle()
    lifecycle.transactionEditing = store
    client.merchants = [cafe]
    await store.loadMerchants()
    client.categories = [TransactionCategory(id: BillFixture.id(50), name: "Old")]
    client.beforeCategoryResponse = { await lifecycle.didCommitConnectionChange() }
    await store.loadCategories()
    #expect(store.categories.isEmpty)
    #expect(store.merchants.isEmpty)

    client.beforeCategoryResponse = {}
    client.categories = [TransactionCategory(id: BillFixture.id(51), name: "New")]
    await store.loadCategories()
    #expect(store.categories == client.categories)
    #expect(client.categoryReads == 2)
  }

  @Test("A new category joins the list; a taken name says so and adds nothing")
  func createCategory() async throws {
    let client = EnrichmentClientFake()
    client.categories = [TransactionCategory(id: BillFixture.id(50), name: "Rent")]
    let (store, changes) = makeStore(client)
    await store.loadCategories()

    let pets = try await store.createCategory(name: "Pets")
    #expect(store.categories.map(\.name) == ["Pets", "Rent"])
    #expect(pets.name == "Pets")
    // A category alone changes no transaction.
    #expect(changes().isEmpty)

    client.writeFailure = SureAPIError.validation
    do {
      _ = try await store.createCategory(name: "Pets")
      Issue.record("Expected a failure")
    } catch {
      #expect((error as? TransactionEditingFailure)?.message.contains("name") == true)
    }
    #expect(store.categories.count == 2)
  }

  @Test("Setting tags and a merchant tells open lists; the same choice sends nothing")
  func tagsAndMerchant() async throws {
    let client = EnrichmentClientFake(tags: [work, trip])
    client.merchants = [cafe]
    let (store, changes) = makeStore(client)
    let transaction = BillFixture.payment(1, day: 10)

    let tagged = try await store.setTags([work.id, trip.id], for: transaction)
    #expect(tagged.detail.tags == ["Work", "Trip"])
    _ = try await store.setTags([trip.id, work.id], for: tagged)
    let cleared = try await store.setTags([], for: tagged)
    #expect(cleared.detail.tagIDs.isEmpty)

    let placed = try await store.setMerchant(cafe, for: transaction)
    #expect(placed.detail.merchantID == cafe.id)
    _ = try await store.setMerchant(cafe, for: placed)

    #expect(client.writes == ["set tags 2", "set tags 0", "set merchant"])
    #expect(changes() == [.saved(tagged), .saved(cleared), .saved(placed)])
  }

  @Test("A refused tag or merchant write says why and changes nothing")
  func refused() async {
    let client = EnrichmentClientFake(tags: [work])
    client.writeFailure = SureAPIError.forbidden
    let (store, changes) = makeStore(client)
    let transaction = BillFixture.payment(1, day: 10)

    await #expect(throws: TransactionEditingFailure.self) { _ = try await store.setTags([work.id], for: transaction) }
    do {
      _ = try await store.setMerchant(cafe, for: transaction)
      Issue.record("Expected a failure")
    } catch {
      #expect((error as? TransactionEditingFailure)?.message.contains("only read") == true)
    }
    #expect(changes().isEmpty)
  }

  @Test("Open lists follow a tag's rename and removal without loading again")
  func listsFollowTags() async {
    var tagged = BillFixture.payment(1, day: 10)
    tagged.detail.tags = ["Work", "Trip"]
    tagged.detail.tagIDs = [work.id, trip.id]
    let plain = BillFixture.payment(2, day: 11)
    let client = HistoryFake(transactions: [tagged, plain])
    let factory = TransactionHistoryStoreFactory(client: client, calendar: BillFixture.calendar, now: { BillFixture.now })
    let list = factory.makeStore(for: .allActivity)
    await list.load()

    factory.apply(.renamed(TransactionTag(id: work.id, name: "Office")))
    #expect(list.transactions.first { $0.id == tagged.id }?.detail.tags == ["Office", "Trip"])
    factory.apply(.removed(work.id))
    let after = list.transactions.first { $0.id == tagged.id }?.detail
    #expect(after?.tags == ["Trip"])
    #expect(after?.tagIDs == [trip.id])
    #expect(list.transactions.first { $0.id == plain.id } == plain)
    #expect(client.requestCount == 1)
  }

  @Test("A transaction that can be edited always has merchant and tag rows")
  func editableFacts() {
    var transaction = BillFixture.payment(1, day: 10)
    #expect(TransactionFacts(transaction: transaction, accountName: nil).facts.map(\.label) == ["Date", "Category", "From"])

    var facts = TransactionFacts(transaction: transaction, accountName: nil, isEditable: true).facts
    #expect(facts.map(\.label) == ["Date", "Category", "Merchant", "Tags", "From"])
    #expect(facts.first { $0.isMerchant }?.value == "None")
    #expect(facts.first { $0.isTags }?.value == "None")

    // A merchant named like the title is still the merchant.
    transaction.detail.merchantID = cafe.id
    transaction.detail.merchantLogoURL = URL(string: "https://images.example.com/cafe.png")
    transaction.detail.tags = ["Work"]
    transaction.detail.tagIDs = [work.id]
    facts = TransactionFacts(transaction: transaction, accountName: nil, isEditable: true).facts
    #expect(facts.first { $0.isMerchant }?.value == transaction.merchant)
    #expect(facts.first { $0.isTags }?.value == "Work")
    #expect(transaction.knownTags == [work])
  }

  @Test("Downloaded transactions keep the identifiers needed to edit them")
  func snapshotKeepsIdentifiers() throws {
    var transaction = BillFixture.payment(1, day: 10)
    transaction.detail.merchantID = cafe.id
    transaction.detail.merchantLogoURL = URL(string: "https://images.example.com/cafe.png")
    transaction.detail.tags = ["Work"]
    transaction.detail.tagIDs = [work.id]
    let snapshot = FinanceDataSnapshot(
      serverURL: URL(string: "https://sure.example")!, connectionIdentity: "test", balanceSheet: nil,
      accounts: [], transactions: [transaction], budgets: [], insights: [], lastUpdated: nil
    )
    let codec = FinanceDataSnapshotCodec()
    #expect(try codec.decode(try codec.encode(snapshot)).transactions == [transaction])
  }
}

@MainActor
private final class HistoryFake: TransactionHistoryClient {
  var transactions: [FinanceTransaction]
  var requestCount = 0
  init(transactions: [FinanceTransaction]) { self.transactions = transactions }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    requestCount += 1
    return transactions
  }
}
