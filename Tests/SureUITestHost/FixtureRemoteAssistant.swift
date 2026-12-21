import Foundation

actor FixtureRemoteAssistant: RemoteAssistantClient {
  private let date = Date(timeIntervalSince1970: 1_700_000_000)
  private var chats: [UUID: AssistantConversationDetail]

  init() {
    let id = UUID(uuidString: "00000000-0000-4000-8000-000000000701")!
    let saved = AssistantConversation(id: id, title: "Budget planning", updatedAt: date)
    chats = [id: AssistantConversationDetail(conversation: saved, messages: [
      AssistantMessage(id: id, role: .assistant, content: "Saved Sure budget response", date: date)
    ])]
  }

  func fetchConversations() async throws -> [AssistantConversation] { chats.values.map(\.conversation) }

  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    guard let detail = chats[id] else { throw CocoaError(.fileReadNoSuchFile) }
    return detail
  }

  func createChat(title: String) async throws -> UUID {
    let id = UUID()
    let conversation = AssistantConversation(id: id, title: title, updatedAt: date)
    chats[id] = AssistantConversationDetail(conversation: conversation, messages: [])
    return id
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    guard chats[chatID] != nil else { throw CocoaError(.fileReadNoSuchFile) }
    let answer = "Sure fixture response"
    chats[chatID]?.messages.append(AssistantMessage(id: UUID(), role: .user, content: content, date: date))
    chats[chatID]?.messages.append(AssistantMessage(id: UUID(), role: .assistant, content: answer, date: date))
    return answer
  }

  func renameChat(id: UUID, title: String) async throws { chats[id]?.conversation.title = title }
  func deleteChat(id: UUID) async throws { chats[id] = nil }
}

struct FixtureLocalAssistant: LocalAssistantResponding {
  func respond(to prompt: String, conversation: [AssistantMessage]) async throws -> String { "On-device fixture response" }
}

actor FixtureAssistantHistory: LocalAssistantHistory {
  private var conversations: [UUID: AssistantConversationDetail] = [:]

  func load(scope: String?) -> [AssistantConversationDetail] { Array(conversations.values) }
  func lease() -> Int { 0 }
  func save(_ detail: AssistantConversationDetail, scope: String?, lease: Int) { conversations[detail.conversation.id] = detail }
  func rename(id: UUID, title: String, scope: String?, lease: Int) { conversations[id]?.conversation.title = title }
  func delete(id: UUID, scope: String?, lease: Int) { conversations[id] = nil }
}
