import Foundation

protocol LocalAssistantHistory: Sendable {
  func load(scope: String?) async throws -> [AssistantConversationDetail]
  func lease() async -> Int
  func save(_ detail: AssistantConversationDetail, scope: String?, lease: Int) async throws
  /// Does nothing when the scope has no such chat.
  func rename(id: UUID, title: String, scope: String?, lease: Int) async throws
  func delete(id: UUID, scope: String?, lease: Int) async throws
}
