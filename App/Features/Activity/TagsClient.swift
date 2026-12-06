import Foundation

/// The tags a Sure server keeps, and the changes it takes to them.
protocol TagsClient {
  func fetchTags() async throws -> [TransactionTag]
  func createTag(name: String) async throws -> TransactionTag
  func renameTag(id: UUID, name: String) async throws -> TransactionTag
  func deleteTag(id: UUID) async throws
}
