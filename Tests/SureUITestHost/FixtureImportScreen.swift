import SwiftUI
import SureKit

/// Start after file selection. Neither a system picker nor a server is involved.
struct FixtureImportScreen: View {
  @State private var store: ImportUploadStore
  @State private var picked = false

  init(demo: Bool, large: Bool) {
    let server = demo ? SureDemoServer.baseURL : URL(string: "https://sure.example:8443/home")!
    let destination = UploadDestination(serverURL: server, connectionID: "fixture")
    _store = State(initialValue: ImportUploadStore(client: FixtureImports(), reader: FixtureFile(large: large),
      destination: { destination }))
  }

  var body: some View {
    ImportUploadView(store: store)
      .task {
        guard !picked else { return }
        picked = true
        await store.pick(URL(fileURLWithPath: "/sample"))
      }
  }
}

private struct FixtureFile: ImportFileReading {
  let large: Bool
  func read(_ url: URL) async throws -> ImportFile {
    if large {
      let line = String(repeating: "x", count: 1024 * 1024 - 1) + "\n"
      return ImportFile(name: "sample.ndjson", content: String(repeating: line, count: 11))
    }
    return ImportFile(name: "sample.csv", content: "Date,Amount,Description\n2026-01-02,-1.00,Cafe\n")
  }
}

private struct FixtureImports: ImportsClient {
  func checkImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportCheck {
    ImportCheck(isValid: true, rowsCount: 1, validRowsCount: 1, invalidRowsCount: 0,
      headers: ["Date", "Amount", "Description"], requiredHeaders: [], missingRequiredHeaders: [], problems: [], warnings: [])
  }

  func createImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportDetail {
    let record = ImportRecord(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
      typeName: "TransactionImport", status: .importing, createdAt: .distantPast, updatedAt: .distantPast,
      accountID: nil, rowsCount: 1, error: nil, isUploaded: true, isConfigured: true, isTerminal: false)
    return ImportDetail(record: record, isCleaned: true, isPublishable: false, isRevertable: false,
      stats: .init(rows: 1, validRows: 1, invalidRows: 0, mappings: 0, unassignedMappings: 0))
  }

  func fetchImports() async throws -> [ImportRecord] { [] }
  func fetchImport(id: UUID) async throws -> ImportDetail { throw CancellationError() }
  func fetchImportRows(id: UUID, page: Int) async throws -> ImportRowPage { throw CancellationError() }
  func openImportSession(clientSessionID: String, expectedChunks: Int, destination: UploadDestination) async throws -> ImportSession {
    throw CancellationError()
  }
  func uploadImportChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String,
                         destination: UploadDestination) async throws -> ImportSession { throw CancellationError() }
  func fetchImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession { throw CancellationError() }
  func publishImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession { throw CancellationError() }
}
