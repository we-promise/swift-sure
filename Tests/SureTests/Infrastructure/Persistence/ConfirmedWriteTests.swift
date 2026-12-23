import Foundation
import SureKit
import Testing
@testable import Sure

@MainActor
@Suite("Confirmed changes in downloaded data")
struct ConfirmedWriteTests {
  private let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  private let server = URL(string: "https://sure.example")!
  private let chatID = UUID(uuidString: "00000000-0000-4000-8000-000000000701")!
  private let gate = BackendAccessGate(now: { testReadDate })
  private let reads = FinanceReadFake()

  private func repository(_ responses: [HTTPDataTransportStub.Result] = [], identity: String = "fixture",
                          online: Bool = false) -> CachedFinanceRepository {
    gate.update(expiration: online ? .distantFuture : nil)
    let transport = SureAPITransport(baseURL: server, dataTransport: HTTPDataTransportStub(responses),
      authorizer: HeaderRequestAuthorizer(name: "X-Test", value: "fixture"))
    let live = SureAPIClient(transport: transport)
    return CachedFinanceRepository(base: reads, history: reads, summaries: reads,
      cache: ServerReadCache(directory: directory), gate: gate, identity: { (server, identity) },
      now: { testReadDate }, remote: live, writes: live)
  }

  private func window(_ days: Int, _ accountID: UUID? = nil) throws -> TransactionHistoryRequest {
    try .init(accountID: accountID,
      dateWindow: TransactionDateWindow(inclusiveDayCount: days, endingAt: testReadDate, calendar: testReadCalendar))
  }

  @Test("Renaming and deleting a downloaded chat retain the other conversations")
  func chatChanges() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let repo = repository([
      try .http(fixture: "chats-page-1"), try .http(fixture: "chats-page-2"), try .http(fixture: "chat-with-reply"),
      try .http(status: 200), try .http(status: 422), try .http(status: 204)
    ], online: true)
    let chats = try await repo.fetchConversations()
    let detail = try await repo.fetchConversation(id: chatID)
    try #require(chats.contains { $0.id == chatID } && !detail.messages.isEmpty)
    try await repo.renameChat(id: chatID, title: "Updated")
    await #expect(throws: SureAPIError.validation) { try await repo.deleteChat(id: chatID) }
    let renamed = repository()
    let list = try await renamed.fetchConversations()
    #expect(list.first { $0.id == chatID }?.title == "Updated")
    let saved = try await renamed.fetchConversation(id: chatID)
    #expect(saved.conversation.title == "Updated")
    #expect(saved.messages.map(\.id) == detail.messages.map(\.id))

    gate.update(expiration: .distantFuture)
    try await repo.deleteChat(id: chatID)
    let reopened = repository()
    #expect(try await reopened.fetchConversations() == chats.filter { $0.id != chatID })
    await #expect(throws: DataFailure.subscription) { _ = try await reopened.fetchConversation(id: chatID) }
  }

  @Test("A new chat or message invalidates incomplete downloads", arguments: [true, false])
  func incompleteChatChanges(create: Bool) async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    var replies: [HTTPDataTransportStub.Result] = [
      try .http(fixture: "chats-page-1"), try .http(fixture: "chats-page-2"), try .http(fixture: "chat-empty")
    ]
    if create {
      replies.append(try .http(fixture: "chat-empty", status: 201))
    } else {
      replies += [try .http(fixture: "chat-empty"), try .http(fixture: "chat-message-submission", status: 201),
        try .http(fixture: "chat-with-reply")]
    }
    let repo = repository(replies, online: true)
    _ = try await repo.fetchConversations()
    _ = try await repo.fetchConversation(id: chatID)
    if create {
      _ = try await repo.createChat(title: "Example")
    } else {
      _ = try await repo.sendMessage("Example", chatID: chatID)
    }
    let reopened = repository()
    await #expect(throws: DataFailure.subscription) { _ = try await reopened.fetchConversations() }
    await #expect(throws: DataFailure.subscription) { _ = try await reopened.fetchConversation(id: chatID) }
  }

  @Test("Deleting the last row repairs all windows and beats a delayed account read")
  func deletion() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let account = try window(31, testReadAccount.id)
    let recent = try window(7)
    let all = try window(31)
    _ = try await repository(identity: "other", online: true).fetchTransactions(account)
    let repo = repository([try .http(status: 422), try .http(status: 200)], online: true)
    for request in [account, all, recent] { _ = try await repo.fetchTransactions(request) }
    await #expect(throws: SureAPIError.validation) { try await repo.deleteTransaction(id: testReadTransaction.id) }
    #expect(try await repository().fetchTransactions(account).map(\.id) == [testReadTransaction.id])
    gate.update(expiration: .distantFuture)

    let barrier = ReadBarrier<[FinanceTransaction]>()
    reads.transactionOperation = { await barrier.wait() }
    let delayed = Task { try await repo.fetchTransactions(account) }
    await barrier.started()
    try await repo.deleteTransaction(id: testReadTransaction.id)
    reads.transactionOperation = nil
    reads.transactions = []
    _ = try await repo.fetchTransactions(recent)
    await barrier.finish([testReadTransaction])
    #expect(try await delayed.value.isEmpty)

    let reopened = repository()
    for request in [account, all, recent] {
      #expect(try await reopened.fetchTransactions(request).isEmpty)
    }
    let latest = await reopened.latestDownloadedTransactions(accountID: testReadAccount.id)
    #expect(latest?.request == account)
    #expect(latest?.transactions.isEmpty == true)
    #expect(try await repository(identity: "other").fetchTransactions(account).map(\.id) == [testReadTransaction.id])
  }

  @Test("Creating and moving a transaction updates only the matching accounts and days")
  func move() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let other = UUID(uuidString: "00000000-0000-4000-8000-000000000102")!
    let recent = try window(7)
    let all = try window(31)
    let source = try window(31, testReadAccount.id)
    let destination = try window(31, other)
    let unrelated = try window(31, chatID)
    let repo = repository([
      try .http(json: response(account: testReadAccount.id, date: "2024-02-15"), status: 201),
      try .http(json: response(account: other, date: "2024-02-01"))
    ], online: true)
    reads.transactions = []
    for request in [source, destination, all, recent, unrelated] { _ = try await repo.fetchTransactions(request) }
    let draft = TransactionDraft(name: "Market", amount: testReadTransaction.amount, classification: .expense,
      date: testReadTransaction.date, categoryID: nil, notes: "")
    let saved = try await repo.createTransaction(draft, accountID: testReadAccount.id, externalID: chatID)
    let created = repository()
    #expect(try await created.fetchTransactions(recent) == [saved])
    #expect(try await created.fetchTransactions(source) == [saved])
    #expect(try await created.fetchTransactions(destination).isEmpty)
    gate.update(expiration: .distantFuture)
    let moved = try await repo.updateTransaction(id: saved.id, .init(date: LocalDate(year: 2024, month: 2, day: 1)))
    let reopened = repository()
    for request in [source, recent, unrelated] { #expect(try await reopened.fetchTransactions(request).isEmpty) }
    for request in [destination, all] { #expect(try await reopened.fetchTransactions(request) == [moved]) }
  }

  private func response(account: UUID, date: String) -> String {
    """
    {"id":"\(testReadTransaction.id)","date":"\(date)","amount":"$25.00","amount_cents":2500,
     "signed_amount_cents":-2500,"currency":"USD","name":"Market","classification":"expense","tags":[],
     "account":{"id":"\(account)","name":"Checking","account_type":"depository"},
     "created_at":"2024-02-15T10:00:00Z","updated_at":"2024-02-15T10:00:00Z"}
    """
  }

  @Test("Existing downloads keep their original fetch date and can use the last exact coverage")
  func versionOne() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let cache = ServerReadCache(directory: directory)
    let scope = server.absoluteString + "\nfixture"
    let request = try window(31, testReadAccount.id)
    let key = CachedFinanceRepository.transactionKey(request)
    let oldDate = testReadDate.addingTimeInterval(-3600)
    let empty = FinanceDataSnapshot(serverURL: server, connectionIdentity: "fixture", accounts: [],
      transactions: [], budgets: [], insights: [], lastUpdated: nil)
    let payload = try FinanceDataSnapshotCodec().encode(empty)
    let pointer = try JSONEncoder().encode(TransactionWindowPointer(request))
    let lease = await cache.lease()
    try await cache.write(.init(version: 1, fetchedAt: oldDate, payload: payload), scope: scope, key: key, lease: lease)
    try await cache.write(.init(version: 1, fetchedAt: oldDate, payload: pointer), scope: scope,
      key: CachedFinanceRepository.latestWindowKey(request.accountID), lease: lease)
    await cache.apply(.transaction(.saved(testReadTransaction)), scope: scope)
    let download = await repository().latestDownloadedTransactions(accountID: request.accountID)
    #expect(download?.transactions.map(\.id) == [testReadTransaction.id])
    #expect(download?.metadata.fetchedAt == oldDate)
    #expect(try await cache.read(scope: scope, key: key)?.window?.request == request)
  }

  @Test("Renamed and removed tags follow each cached transaction")
  func tags() async throws {
    defer { try? FileManager.default.removeItem(at: directory) }
    let tag = """
    {"id":"\(chatID)","name":"Office","color":"#e99537",
     "created_at":"2024-02-15T10:00:00Z","updated_at":"2024-02-15T10:00:00Z"}
    """
    let repo = repository([try .http(json: tag), try .http(status: 204)], online: true)
    reads.transactions[0].detail.tags = ["Work"]
    reads.transactions[0].detail.tagIDs = [chatID]
    let requests = try [window(31, testReadAccount.id), window(7)]
    for request in requests { _ = try await repo.fetchTransactions(request) }
    _ = try await repo.renameTag(id: chatID, name: "Office")
    let renamed = repository()
    for request in requests {
      #expect(try await renamed.fetchTransactions(request).first?.detail.tags == ["Office"])
    }
    gate.update(expiration: .distantFuture)
    try await repo.deleteTag(id: chatID)
    let reopened = repository()
    for request in requests {
      let row = try await reopened.fetchTransactions(request).first
      #expect(row?.detail.tags == [])
      #expect(row?.detail.tagIDs == [])
    }
  }
}
