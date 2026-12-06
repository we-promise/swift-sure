import Foundation

/// Imports, exports and family settings for the connected session. Every
/// call is live: none is cached, so a failed write can never look as if it
/// went through, and an export's state is never an old one.
@MainActor
struct DataTransferRepository: ImportsClient, ExportsClient, FamilySettingsClient {
  var session: CachedFinanceRepository
  var imports: ImportsAPIClient
  var importSessions: ImportSessionsAPIClient
  var exports: FamilyExportsAPIClient
  var settings: FamilySettingsAPIClient

  func fetchImports() async throws -> [ImportRecord] {
    try await session.liveSession { try await imports.fetchAll() }
  }
  func fetchImport(id: UUID) async throws -> ImportDetail {
    try await session.liveSession { try await imports.fetch(id: id) }
  }
  func fetchImportRows(id: UUID, page: Int) async throws -> ImportRowPage {
    try await session.liveSession { try await imports.fetchRows(id: id, page: page) }
  }
  func checkImport(_ draft: ImportDraft) async throws -> ImportCheck {
    try await session.liveSession { try await imports.preflight(draft) }
  }
  func createImport(_ draft: ImportDraft) async throws -> ImportDetail {
    try await session.liveSession { try await imports.create(draft) }
  }
  func openImportSession(clientSessionID: String, expectedChunks: Int) async throws -> ImportSession {
    try await session.liveSession {
      try await importSessions.create(clientSessionID: clientSessionID, expectedChunks: expectedChunks)
    }
  }
  func fetchImportSession(id: UUID) async throws -> ImportSession {
    try await session.liveSession { try await importSessions.fetch(id: id) }
  }
  func uploadImportChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String) async throws -> ImportSession {
    try await session.liveSession {
      try await importSessions.uploadChunk(
        sessionID: sessionID, sequence: sequence, clientChunkID: clientChunkID, content: content
      )
    }
  }
  func publishImportSession(id: UUID) async throws -> ImportSession {
    try await session.liveSession { try await importSessions.publish(id: id) }
  }

  func fetchExports() async throws -> [DataExport] {
    try await session.liveSession { try await exports.fetchAll() }
  }
  func fetchExport(id: UUID) async throws -> DataExport {
    try await session.liveSession { try await exports.fetch(id: id) }
  }
  func requestExport() async throws -> DataExport {
    try await session.liveSession { try await exports.request() }
  }
  func downloadExport(id: UUID) async throws -> Data {
    try await session.liveSession {
      // Confirms the export is still there and ready, with a sign-in that
      // the main transport renews when it has expired.
      _ = try await exports.fetch(id: id)
      return try await exports.download(id: id)
    }
  }

  func fetchFamilySettings() async throws -> FamilySettings {
    try await session.liveSession { try await settings.fetch() }
  }
}
