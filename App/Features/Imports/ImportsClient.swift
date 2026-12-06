import Foundation

/// What a Sure server offers for imports.
protocol ImportsClient {
  /// Every import, across every page.
  func fetchImports() async throws -> [ImportRecord]
  func fetchImport(id: UUID) async throws -> ImportDetail
  func fetchImportRows(id: UUID, page: Int) async throws -> ImportRowPage
  /// Asks Sure what it makes of a file. Nothing is saved.
  func checkImport(_ draft: ImportDraft) async throws -> ImportCheck
  /// Uploads a file and starts importing it.
  func createImport(_ draft: ImportDraft) async throws -> ImportDetail
  /// Opens a session for a Sure export sent in parts, or gets the one
  /// already opened under the same identifier.
  func openImportSession(clientSessionID: String, expectedChunks: Int) async throws -> ImportSession
  func fetchImportSession(id: UUID) async throws -> ImportSession
  func uploadImportChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String) async throws -> ImportSession
  /// Starts processing the session's parts.
  func publishImportSession(id: UUID) async throws -> ImportSession
}
