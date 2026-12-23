import Foundation

/// What a Sure server offers for imports.
protocol ImportsClient {
  /// Every import, across every page.
  func fetchImports() async throws -> [ImportRecord]
  func fetchImport(id: UUID) async throws -> ImportDetail
  func fetchImportRows(id: UUID, page: Int) async throws -> ImportRowPage
  /// Asks Sure what it makes of a file. Nothing is saved.
  func checkImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportCheck
  /// Uploads a file and starts importing it.
  func createImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportDetail
  /// Opens a session for a Sure export sent in parts, or gets the one
  /// already opened under the same identifier.
  func openImportSession(clientSessionID: String, expectedChunks: Int, destination: UploadDestination) async throws -> ImportSession
  func fetchImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession
  func uploadImportChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String, destination: UploadDestination) async throws -> ImportSession
  /// Starts processing the session's parts.
  func publishImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession
}
