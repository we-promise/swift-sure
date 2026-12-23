import Foundation
import SureKit
import Testing
@testable import Sure

@MainActor
@Suite("Assistant store")
struct AssistantStoreTests {
  @Test("Local messages use the injected on-device responder")
  func localResponse() async {
    let remoteAssistant = RemoteAssistantSpy()
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: remoteAssistant,
      localResponse: "A private on-device answer."
    )
    store.draft = "How am I doing?"

    await store.send(to: .localModel)

    let remoteSnapshot = await remoteAssistant.snapshot()
    #expect(store.messages.suffix(2).map(\.content) == [
      "How am I doing?",
      "A private on-device answer."
    ])
    #expect(store.errorMessage == nil)
    #expect(remoteSnapshot.createChatCount == 0)
  }

  @Test("The transcript leaves out the greeting, and names the reply that just arrived")
  func transcriptAndLatestReply() async {
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: false),
      remoteAssistant: RemoteAssistantSpy(),
      localResponse: "A private on-device answer."
    )
    #expect(store.messages.count == 1)
    #expect(store.transcript.isEmpty)
    #expect(store.activeDestination == nil)
    #expect(store.latestReplyID == nil)

    store.draft = "How am I doing?"
    await store.send(to: .localModel)

    #expect(store.transcript.map(\.content) == ["How am I doing?", "A private on-device answer."])
    #expect(store.activeDestination == .localModel)
    #expect(store.latestReplyID == store.messages.last?.id)

    store.startNewConversation()

    #expect(store.transcript.isEmpty)
    #expect(store.activeDestination == nil)
    #expect(store.latestReplyID == nil)
  }

  @Test("Remote messages reuse the injected chat")
  func remoteChatReuse() async {
    let remoteAssistant = RemoteAssistantSpy()
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: remoteAssistant
    )

    store.draft = "First question"
    await store.send(to: .sureServer)
    store.draft = "Second question"
    await store.send(to: .sureServer)

    let snapshot = await remoteAssistant.snapshot()
    #expect(snapshot.createChatCount == 1)
    #expect(snapshot.messages == ["First question", "Second question"])
    #expect(snapshot.chatIDs == [deterministicUUID(1), deterministicUUID(1)])
    #expect(store.messages.last?.content == "Sure answered: Second question")
  }

  @Test("Loads and switches between saved conversations")
  func savedConversationSelection() async {
    let conversation = AssistantConversation(
      id: deterministicUUID(7),
      title: "Review unusually high restaurant spending this month",
      updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )
    let detail = AssistantConversationDetail(
      conversation: conversation,
      messages: [
        AssistantMessage(
          id: deterministicUUID(8),
          role: .user,
          content: "Why is dining higher?",
          date: Date(timeIntervalSince1970: 1_700_000_090)
        ),
        AssistantMessage(
          id: deterministicUUID(9),
          role: .assistant,
          content: "Three extra restaurant visits drove the increase.",
          date: Date(timeIntervalSince1970: 1_700_000_100)
        )
      ]
    )
    let remote = RemoteAssistantSpy(conversations: [conversation], details: [conversation.id: detail])
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: remote
    )

    await store.refreshConversations()
    await store.selectConversation(conversation)

    #expect(store.conversations == [conversation])
    #expect(store.selectedConversationID == conversation.id)
    #expect(store.messages.map(\.content) == [
      "Why is dining higher?",
      "Three extra restaurant visits drove the increase."
    ])
  }

  @Test("A delayed list or selection cannot undo a confirmed chat change",
    arguments: [true, false], [true, false])
  func delayedReads(delete: Bool, cached: Bool) async throws {
    let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let chat = AssistantConversation(id: deterministicUUID(7), title: "Original", updatedAt: testReadDate)
    let remote = RemoteAssistantSpy(conversations: [chat], details: [chat.id: .init(conversation: chat, messages: [])])
    let gate = BackendAccessGate(now: { testReadDate })
    gate.update(expiration: .distantFuture)
    func repository() -> CachedFinanceRepository {
      let reads = FinanceReadFake()
      return CachedFinanceRepository(base: reads, history: reads, summaries: reads,
        cache: ServerReadCache(directory: directory), gate: gate, identity: { (URL(string: "https://sure.example")!, "fixture") },
        now: { testReadDate }, remote: remote)
    }
    let client: any RemoteAssistantClient = cached ? repository() : remote
    let store = makeStore(connection: AssistantConnectionStub(isConfigured: true), remoteAssistant: client)
    await store.refreshConversations()
    _ = try await client.fetchConversation(id: chat.id)
    let lists = ReadBarrier<[AssistantConversation]>()
    let details = ReadBarrier<AssistantConversationDetail>()
    await remote.delay(lists: lists, details: details)
    let refresh = Task { await store.refreshConversations() }
    let selection = Task { await store.selectConversation(chat) }
    await lists.started()
    await details.started()
    if delete {
      #expect(await store.delete(chat.id, isLocal: false))
    } else {
      #expect(await store.rename(chat.id, isLocal: false, to: "Updated"))
    }
    await lists.finish([chat])
    await details.finish(.init(conversation: chat, messages: []))
    await refresh.value
    await selection.value
    #expect(store.conversations.map(\.title) == (delete ? [] : ["Updated"]))
    #expect(store.selectedConversationID == nil)
    #expect(!store.isLoadingConversation)
    #expect(!store.isLoadingConversations)
    #expect(store.conversationErrorMessage == nil)
    if cached {
      gate.update(expiration: nil)
      let reopened = repository()
      #expect(try await reopened.fetchConversations() == store.conversations)
      let detail = try? await reopened.fetchConversation(id: chat.id)
      #expect(detail?.conversation.title == (delete ? nil : "Updated"))
    }
  }

  @Test("A Sure chat can be renamed and deleted, and deleting the open one starts a new chat")
  func renameAndDeleteRemote() async {
    let conversation = AssistantConversation(
      id: deterministicUUID(7), title: "Old name", updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )
    let detail = AssistantConversationDetail(conversation: conversation, messages: [
      AssistantMessage(id: deterministicUUID(8), role: .user, content: "Hi", date: conversation.updatedAt)
    ])
    let remote = RemoteAssistantSpy(conversations: [conversation], details: [conversation.id: detail])
    let store = makeStore(connection: AssistantConnectionStub(isConfigured: true), remoteAssistant: remote)
    await store.refreshConversations()
    await store.selectConversation(conversation)

    #expect(await store.rename(conversation.id, isLocal: false, to: "  New name  "))
    #expect(store.conversations.map(\.title) == ["New name"])
    #expect(await remote.renamed == [conversation.id: "New name"])
    #expect(await !store.rename(conversation.id, isLocal: false, to: "   "))

    await remote.failChanges()
    #expect(await !store.delete(conversation.id, isLocal: false))
    #expect(store.conversations.count == 1)
    #expect(store.historyActionError != nil)
  }

  @Test("Deleting the open Sure chat removes it and opens a new chat")
  func deleteOpenRemote() async {
    let conversation = AssistantConversation(
      id: deterministicUUID(7), title: "Old name", updatedAt: Date(timeIntervalSince1970: 1_700_000_100)
    )
    let detail = AssistantConversationDetail(conversation: conversation, messages: [
      AssistantMessage(id: deterministicUUID(8), role: .user, content: "Hi", date: conversation.updatedAt)
    ])
    let remote = RemoteAssistantSpy(conversations: [conversation], details: [conversation.id: detail])
    let store = makeStore(connection: AssistantConnectionStub(isConfigured: true), remoteAssistant: remote)
    await store.refreshConversations()
    await store.selectConversation(conversation)

    #expect(await store.delete(conversation.id, isLocal: false))
    #expect(store.conversations.isEmpty)
    #expect(await remote.deleted == [conversation.id])
    #expect(!store.hasOpenChat)
  }

  @Test("An on-device chat keeps its new name through the next message, and can be deleted")
  func renameAndDeleteLocal() async throws {
    let history = TestLocalAssistantHistory()
    let connection = AssistantConnectionStub(isConfigured: false)
    let store = makeStore(connection: connection, localHistory: history)
    store.draft = "First local chat"
    await store.send(to: .localModel)
    let id = try #require(store.selectedLocalConversationID)

    #expect(await store.rename(id, isLocal: true, to: "Groceries"))
    store.draft = "A follow-up"
    await store.send(to: .localModel)
    #expect(store.localConversations.map(\.conversation.title) == ["Groceries"])

    let reopened = makeStore(connection: connection, localHistory: history)
    await reopened.refreshHistory()
    #expect(reopened.localConversations.map(\.conversation.title) == ["Groceries"])

    #expect(await store.delete(id, isLocal: true))
    #expect(store.localConversations.isEmpty)
    #expect(!store.hasOpenChat)
    await reopened.refreshHistory()
    #expect(reopened.localConversations.isEmpty)
  }

  @Test("Previously saved on-device chats reopen newest first without Sure")
  func localConversationHistory() async throws {
    let history = TestLocalAssistantHistory()
    let connection = AssistantConnectionStub(isConfigured: false)
    let store = makeStore(connection: connection, localHistory: history)
    store.draft = "First local chat"
    await store.send(to: .localModel)
    store.startNewConversation()
    store.draft = "Second local chat"
    await store.send(to: .localModel)
    store.startNewConversation()

    let reopened = makeStore(connection: connection, localHistory: history)
    await reopened.refreshHistory()
    #expect(reopened.localConversations.map(\.conversation.title) == ["Second local chat", "First local chat"])
    let first = try #require(reopened.localConversations.last)
    reopened.selectLocalConversation(first)
    #expect(reopened.selectedLocalConversationID == first.conversation.id)
    #expect(reopened.messages.suffix(2).map(\.content) == ["First local chat", "Local answer"])
    reopened.draft = "First chat follow-up"
    await reopened.send(to: .localModel)

    let saved = try #require(reopened.localConversations.first { $0.conversation.id == first.conversation.id })
    #expect(reopened.localConversations.count == 2)
    #expect(saved.messages.map(\.content) == ["First local chat", "Local answer", "First chat follow-up", "Local answer"])
  }

  @Test("Switching destinations keeps the saved transcripts separate")
  func historyDestinations() async throws {
    let remote = RemoteAssistantSpy()
    let history = TestLocalAssistantHistory()
    let store = makeStore(connection: AssistantConnectionStub(isConfigured: true), remoteAssistant: remote, localHistory: history)
    store.draft = "Private question"
    await store.send(to: .localModel)
    store.draft = "Server question"
    await store.send(to: .sureServer)
    store.draft = "Another private question"
    await store.send(to: .localModel)

    #expect(await remote.snapshot().messages == ["Server question"])
    #expect(store.conversations.map(\.title) == ["Server question"])
    let local = await history.load(scope: nil)
    #expect(Set(local.map(\.conversation.title)) == ["Private question", "Another private question"])
    #expect(!local.flatMap(\.messages).contains { $0.content.contains("Server question") })
  }

  @Test("Signing in keeps standalone chats visible and isolates connected history")
  func localHistoryConnectionScope() async throws {
    let history = TestLocalAssistantHistory()
    let disconnected = makeStore(connection: AssistantConnectionStub(isConfigured: false), localHistory: history)
    disconnected.draft = "Standalone question"
    await disconnected.send(to: .localModel)

    let connected = makeStore(connection: AssistantConnectionStub(isConfigured: true), localHistory: history,
      historyScope: "sure-account-one")
    await connected.refreshHistory()
    let standalone = try #require(connected.localConversations.first)
    connected.selectLocalConversation(standalone)
    connected.draft = "Follow-up with synced data"
    await connected.send(to: .localModel)
    await connected.refreshHistory()
    #expect(connected.localConversations.count == 1)
    #expect(connected.localConversations.first?.messages.contains { $0.content == "Follow-up with synced data" } == true)

    let differentAccount = makeStore(connection: AssistantConnectionStub(isConfigured: true), localHistory: history,
      historyScope: "sure-account-two")
    await differentAccount.refreshHistory()
    #expect(differentAccount.localConversations.first?.messages.map(\.content) == ["Standalone question", "Local answer"])
  }

  @Test("Logout prevents an open window from saving its erased transcript again")
  func logoutInvalidatesAssistantInEveryWindow() async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: directory) }
    let history = LocalAssistantHistoryFile(directory: directory)
    let connection = AssistantConnectionStub(isConfigured: true)
    let firstWindow = makeStore(connection: connection, localHistory: history, historyScope: "account")
    let secondWindow = makeStore(connection: connection, localHistory: history, historyScope: "account")
    let lifecycle = ApplicationConnectionLifecycle()
    lifecycle.clearAssistantHistory = { try await history.removeAll() }

    firstWindow.draft = "Private account question"
    await firstWindow.send(to: .localModel)
    await secondWindow.refreshLocalConversations()
    let conversation = try #require(secondWindow.localConversations.first)
    secondWindow.selectLocalConversation(conversation)
    #expect(secondWindow.messages.contains { $0.content == "Private account question" })

    connection.isConfigured = false
    connection.sessionGeneration += 1
    await lifecycle.prepareForLogout()
    #expect(lifecycle.dataCleanupFailure == nil)

    // A queued Send from either window can arrive before SwiftUI replaces its store.
    firstWindow.draft = "Queued in the first window"
    secondWindow.draft = "Queued in the second window"
    await firstWindow.send(to: .localModel)
    await secondWindow.send(to: .localModel)
    #expect(try await history.load(scope: "account").isEmpty)

    let signedOutWindow = makeStore(connection: connection, localHistory: history)
    await signedOutWindow.refreshLocalConversations()
    #expect(signedOutWindow.messages.count == 1)
    #expect(signedOutWindow.localConversations.isEmpty)
    signedOutWindow.draft = "A new standalone conversation"
    await signedOutWindow.send(to: .localModel)
    let saved = try await history.load(scope: nil)
    #expect(saved.flatMap(\.messages).map(\.content) == ["A new standalone conversation", "Local answer"])
  }

  @Test("New remote chats use an abbreviated prompt title")
  func remoteChatTitle() async throws {
    let remote = RemoteAssistantSpy()
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: remote
    )
    store.draft = String(repeating: "Long financial question ", count: 8)

    await store.send(to: .sureServer)

    let snapshot = await remote.snapshot()
    let title = try #require(snapshot.titles.first)
    #expect(title.count == 80)
    #expect(title.hasSuffix("…"))
  }

  @Test("Messages use injected identifiers and dates")
  func deterministicMessageMetadata() async {
    let values = AssistantMessageValues()
    let store = AssistantStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: RemoteAssistantSpy(),
      localAssistant: LocalAssistantStub(response: "Local answer"),
      localHistory: TestLocalAssistantHistory(), historyScope: { nil },
      makeID: values.makeID,
      now: values.now
    )
    store.draft = "A local question"

    await store.send(to: .localModel)

    #expect(store.messages.map(\.id) == [
      deterministicUUID(1),
      deterministicUUID(2),
      deterministicUUID(3)
    ])
    #expect(store.messages.map(\.date) == [
      Date(timeIntervalSince1970: 1_700_000_000),
      Date(timeIntervalSince1970: 1_700_000_001),
      Date(timeIntervalSince1970: 1_700_000_002)
    ])
  }

  @Test("Chat opens on a new chat once the open one has sat for ten minutes")
  func staleChatGivesWayToANewOne() async {
    let clock = AssistantClock()
    let store = AssistantStore(
      connection: AssistantConnectionStub(isConfigured: false),
      remoteAssistant: RemoteAssistantSpy(),
      localAssistant: LocalAssistantStub(response: "Local answer"),
      localHistory: TestLocalAssistantHistory(), historyScope: { nil },
      makeID: { UUID() },
      now: { clock.date }
    )
    #expect(!store.hasOpenChat)
    #expect(!store.startFreshIfStale())

    store.draft = "A local question"
    await store.send(to: .localModel)
    #expect(store.hasOpenChat)

    clock.date += AssistantStore.resumeWindow - 1
    #expect(!store.startFreshIfStale())
    #expect(store.transcript.count == 2)

    clock.date += 1
    #expect(store.startFreshIfStale())
    #expect(store.transcript.isEmpty)
    #expect(!store.hasOpenChat)
  }

  @Test("Remote messages require a configured connection")
  func remoteRequiresConnection() async {
    let remoteAssistant = RemoteAssistantSpy()
    let store = makeStore(
      connection: AssistantConnectionStub(isConfigured: false),
      remoteAssistant: remoteAssistant
    )
    store.draft = "Send this"

    await store.send(to: .sureServer)

    let remoteSnapshot = await remoteAssistant.snapshot()
    #expect(store.errorMessage == SureAPIError.unauthorized.localizedDescription)
    #expect(remoteSnapshot.createChatCount == 0)
  }

  @Test("A response failure resets the sending state")
  func responseFailure() async {
    let values = AssistantMessageValues()
    let store = AssistantStore(
      connection: AssistantConnectionStub(isConfigured: true),
      remoteAssistant: RemoteAssistantSpy(),
      localAssistant: FailingLocalAssistantStub(),
      localHistory: TestLocalAssistantHistory(), historyScope: { nil },
      makeID: values.makeID,
      now: values.now
    )
    store.draft = "Fail this response"

    await store.send(to: .localModel)

    #expect(store.isResponding == false)
    #expect(store.errorMessage == AssistantTestFailure.expected.localizedDescription)
  }

  @Test("A session change discards an in-flight reply and its remote chat")
  func sessionChangeInvalidatesReply() async {
    let connection = AssistantConnectionStub(isConfigured: true)
    let remote = SessionSwitchRemoteAssistant()
    let values = AssistantMessageValues()
    let store = AssistantStore(
      connection: connection,
      remoteAssistant: remote,
      localAssistant: LocalAssistantStub(response: "Local answer"),
      localHistory: TestLocalAssistantHistory(), historyScope: { nil },
      makeID: values.makeID,
      now: values.now
    )
    store.draft = "Old account question"
    let firstSend = Task { await store.send(to: .sureServer) }
    await remote.waitUntilFirstMessageStarted()

    connection.sessionGeneration += 1
    await remote.completeFirstMessage()
    await firstSend.value

    #expect(!store.messages.map(\.content).contains("Old account answer"))
    #expect(store.errorMessage == nil)

    let newStore = makeStore(connection: connection, remoteAssistant: remote)
    newStore.draft = "New account question"
    await newStore.send(to: .sureServer)
    #expect(await remote.createCount == 2)
    #expect(newStore.messages.last?.content == "New account answer")
  }

  @Test("A session change during chat creation discards the old chat before sending")
  func sessionChangeInvalidatesChatCreation() async {
    let connection = AssistantConnectionStub(isConfigured: true)
    let remote = SuspendedChatCreationRemoteAssistant()
    let values = AssistantMessageValues()
    let store = AssistantStore(
      connection: connection,
      remoteAssistant: remote,
      localAssistant: LocalAssistantStub(response: "Local answer"),
      localHistory: TestLocalAssistantHistory(), historyScope: { nil },
      makeID: values.makeID,
      now: values.now
    )
    store.draft = "Old account question"
    let firstSend = Task { await store.send(to: .sureServer) }
    await remote.waitUntilFirstCreationStarted()

    connection.sessionGeneration += 1
    await remote.completeFirstCreation()
    await firstSend.value

    var snapshot = await remote.snapshot()
    #expect(snapshot.createChatCount == 1)
    #expect(snapshot.messages.isEmpty)
    #expect(snapshot.chatIDs.isEmpty)
    #expect(store.errorMessage == nil)

    let newStore = makeStore(connection: connection, remoteAssistant: remote)
    newStore.draft = "New account question"
    await newStore.send(to: .sureServer)

    snapshot = await remote.snapshot()
    #expect(snapshot.createChatCount == 2)
    #expect(snapshot.messages == ["New account question"])
    #expect(snapshot.chatIDs == [deterministicUUID(2)])
    #expect(newStore.messages.last?.content == "Sure answered: New account question")
  }

  private func makeStore(
    connection: AssistantConnectionStub,
    remoteAssistant: any RemoteAssistantClient = RemoteAssistantSpy(),
    localResponse: String = "Local answer",
    localHistory: any LocalAssistantHistory = TestLocalAssistantHistory(),
    historyScope: String? = nil
  ) -> AssistantStore {
    let values = AssistantMessageValues()
    return AssistantStore(
      connection: connection,
      remoteAssistant: remoteAssistant,
      localAssistant: LocalAssistantStub(response: localResponse),
      localHistory: localHistory, historyScope: { historyScope },
      makeID: values.makeID,
      now: values.now
    )
  }
}

private actor TestLocalAssistantHistory: LocalAssistantHistory {
  private var details: [String?: [AssistantConversationDetail]] = [:]

  func load(scope: String?) -> [AssistantConversationDetail] { details[scope, default: []] }
  func lease() -> Int { 0 }

  func save(_ detail: AssistantConversationDetail, scope: String?, lease: Int) {
    details[scope, default: []].removeAll { $0.conversation.id == detail.conversation.id }
    details[scope, default: []].append(detail)
  }

  func rename(id: UUID, title: String, scope: String?, lease: Int) {
    guard let index = details[scope]?.firstIndex(where: { $0.conversation.id == id }) else { return }
    details[scope]?[index].conversation.title = title
  }

  func delete(id: UUID, scope: String?, lease: Int) {
    details[scope]?.removeAll { $0.conversation.id == id }
  }
}

private final class AssistantConnectionStub: ConnectionStateProviding {
  var isConfigured: Bool
  var sessionGeneration = 0

  init(isConfigured: Bool) {
    self.isConfigured = isConfigured
  }
}

@MainActor
private struct LocalAssistantStub: LocalAssistantResponding {
  var response: String

  func respond(to prompt: String, conversation: [AssistantMessage]) async throws -> String {
    response
  }
}

@MainActor
private struct FailingLocalAssistantStub: LocalAssistantResponding {
  func respond(to prompt: String, conversation: [AssistantMessage]) async throws -> String {
    throw AssistantTestFailure.expected
  }
}

private actor RemoteAssistantSpy: RemoteAssistantClient {
  private var createChatCount = 0
  private var messages: [String] = []
  private var chatIDs: [UUID] = []
  private var titles: [String] = []
  private var conversations: [AssistantConversation]
  private var details: [UUID: AssistantConversationDetail]
  private var listsBarrier: ReadBarrier<[AssistantConversation]>?
  private var detailsBarrier: ReadBarrier<AssistantConversationDetail>?

  func delay(lists: ReadBarrier<[AssistantConversation]>, details: ReadBarrier<AssistantConversationDetail>) {
    listsBarrier = lists
    detailsBarrier = details
  }

  init(
    conversations: [AssistantConversation] = [],
    details: [UUID: AssistantConversationDetail] = [:]
  ) {
    self.conversations = conversations
    self.details = details
  }

  func fetchConversations() async throws -> [AssistantConversation] {
    await listsBarrier?.wait() ?? conversations
  }

  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    if let detailsBarrier { return await detailsBarrier.wait() }
    guard let detail = details[id] else { throw AssistantTestFailure.expected }
    return detail
  }

  func createChat(title: String) async throws -> UUID {
    createChatCount += 1
    titles.append(title)
    return deterministicUUID(createChatCount)
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    messages.append(content)
    chatIDs.append(chatID)
    return "Sure answered: \(content)"
  }

  private(set) var renamed: [UUID: String] = [:]
  private(set) var deleted: [UUID] = []
  private var failsChanges = false

  func failChanges() { failsChanges = true }

  func renameChat(id: UUID, title: String) async throws {
    if failsChanges { throw AssistantTestFailure.expected }
    renamed[id] = title
  }

  func deleteChat(id: UUID) async throws {
    if failsChanges { throw AssistantTestFailure.expected }
    deleted.append(id)
  }

  func snapshot() -> RemoteAssistantSnapshot {
    RemoteAssistantSnapshot(
      createChatCount: createChatCount,
      messages: messages,
      chatIDs: chatIDs,
      titles: titles
    )
  }
}

private actor SessionSwitchRemoteAssistant: RemoteAssistantClient {
  func renameChat(id: UUID, title: String) async throws {}
  func deleteChat(id: UUID) async throws {}

  private(set) var createCount = 0
  private var messageCount = 0
  private var firstMessageContinuation: CheckedContinuation<Void, Never>?
  private var startWaiters: [CheckedContinuation<Void, Never>] = []
  private var firstMessageStarted = false

  func fetchConversations() async throws -> [AssistantConversation] { [] }

  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    throw AssistantTestFailure.expected
  }

  func createChat(title: String) async throws -> UUID {
    createCount += 1
    return deterministicUUID(createCount)
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    messageCount += 1
    if messageCount == 1 {
      await withCheckedContinuation { continuation in
        firstMessageContinuation = continuation
        firstMessageStarted = true
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
      }
      return "Old account answer"
    }
    return "New account answer"
  }

  func waitUntilFirstMessageStarted() async {
    guard !firstMessageStarted else { return }
    await withCheckedContinuation { continuation in
      startWaiters.append(continuation)
    }
  }

  func completeFirstMessage() {
    firstMessageContinuation?.resume()
    firstMessageContinuation = nil
  }
}

private actor SuspendedChatCreationRemoteAssistant: RemoteAssistantClient {
  func renameChat(id: UUID, title: String) async throws {}
  func deleteChat(id: UUID) async throws {}

  private var createCount = 0
  private var messages: [String] = []
  private var chatIDs: [UUID] = []
  private var firstCreationContinuation: CheckedContinuation<Void, Never>?
  private var startWaiters: [CheckedContinuation<Void, Never>] = []
  private var firstCreationStarted = false

  func fetchConversations() async throws -> [AssistantConversation] { [] }

  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    throw AssistantTestFailure.expected
  }

  func createChat(title: String) async throws -> UUID {
    createCount += 1
    let identifier = deterministicUUID(createCount)
    if createCount == 1 {
      await withCheckedContinuation { continuation in
        firstCreationContinuation = continuation
        firstCreationStarted = true
        let waiters = startWaiters
        startWaiters.removeAll()
        waiters.forEach { $0.resume() }
      }
    }
    return identifier
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    messages.append(content)
    chatIDs.append(chatID)
    return "Sure answered: \(content)"
  }

  func waitUntilFirstCreationStarted() async {
    guard !firstCreationStarted else { return }
    await withCheckedContinuation { continuation in
      startWaiters.append(continuation)
    }
  }

  func completeFirstCreation() {
    firstCreationContinuation?.resume()
    firstCreationContinuation = nil
  }

  func snapshot() -> RemoteAssistantSnapshot {
    RemoteAssistantSnapshot(
      createChatCount: createCount,
      messages: messages,
      chatIDs: chatIDs,
      titles: []
    )
  }
}

private struct RemoteAssistantSnapshot {
  var createChatCount: Int
  var messages: [String]
  var chatIDs: [UUID]
  var titles: [String]
}

private final class AssistantMessageValues {
  private var identifierSequence = 1
  private var dateSequence: TimeInterval = 0

  func makeID() -> UUID {
    defer { identifierSequence += 1 }
    return deterministicUUID(identifierSequence)
  }

  func now() -> Date {
    defer { dateSequence += 1 }
    return Date(timeIntervalSince1970: 1_700_000_000 + dateSequence)
  }
}

private func deterministicUUID(_ sequence: Int) -> UUID {
  UUID(uuid: (
    0, 0, 0, 0,
    0, 0,
    0, 0,
    0, 0,
    0, 0, 0, 0, 0, UInt8(truncatingIfNeeded: sequence)
  ))
}

private enum AssistantTestFailure: LocalizedError {
  case expected

  var errorDescription: String? { "Expected assistant failure" }
}

@MainActor
private final class AssistantClock {
  var date = Date(timeIntervalSince1970: 1_700_000_000)
}
