import Foundation
@testable import Sure

enum ImportFixture {
  static let destination = UploadDestination(serverURL: URL(string: "https://sure.example")!, connectionID: "fixture")
  static let account = UUID(uuidString: "00000000-0000-4000-8000-000000000101")!
  static let sessionID = UUID(uuidString: "00000000-0000-4000-8000-000000000901")!
  static let key = UUID(uuidString: "00000000-0000-4000-8000-00000000AAAA")!

  static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  static func date(_ day: Int) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + Double(day) * 86_400) }

  static func record(_ number: Int, status: ImportRecord.Status = .complete) -> ImportRecord {
    ImportRecord(
      id: id(number), typeName: "TransactionImport", status: status, createdAt: date(number),
      updatedAt: date(number), accountID: account, rowsCount: 12, error: nil,
      isUploaded: true, isConfigured: true, isTerminal: status == .complete
    )
  }

  static func detail(_ number: Int = 1, status: ImportRecord.Status = .importing) -> ImportDetail {
    ImportDetail(
      record: record(number, status: status), isCleaned: true, isPublishable: false, isRevertable: false,
      stats: ImportDetail.Stats(rows: 12, validRows: 10, invalidRows: 2, mappings: 0, unassignedMappings: 0)
    )
  }

  static func row(_ number: Int) -> ImportRow {
    ImportRow(id: id(5_000 + number), number: number, isValid: true, errors: [], date: "2026-01-02",
      name: "Cafe", amount: "-4.50", currency: "USD", account: nil, category: nil)
  }

  static func check(valid: Bool = true, rows: Int = 2, headers: [String] = []) -> ImportCheck {
    ImportCheck(isValid: valid, rowsCount: rows, validRowsCount: nil, invalidRowsCount: nil, headers: headers,
      requiredHeaders: [], missingRequiredHeaders: [], problems: [], warnings: [])
  }

  static func session(_ status: ImportSession.Status = .pending, uploaded: [Int] = []) -> ImportSession {
    ImportSession(id: sessionID, status: status, expectedChunks: nil, uploadedSequences: uploaded, summary: [:])
  }

  static let settings = FamilySettings(
    id: id(9_001), name: "Home", currency: "EUR", locale: "en", dateFormat: "%d.%m.%Y", country: nil,
    timezone: nil, monthStartDay: 1, enabledCurrencies: ["EUR"]
  )
}

@MainActor
final class ImportsClientFake: ImportsClient, FamilySettingsClient {
  var imports: [ImportRecord] = []
  var loadFailure: (any Error)?
  var loads = 0
  var detail: ImportDetail? = ImportFixture.detail()
  var rowPages: [Int: ImportRowPage] = [:]
  var rowsFailure: (any Error)?
  var requestedRowPages: [Int] = []

  /// Answers to `checkImport`, used in order; the last one repeats.
  var checks: [ImportCheck] = [ImportFixture.check()]
  var checkFailure: (any Error)?
  var checkedDrafts: [ImportDraft] = []
  var destinations: [UploadDestination] = []
  var onRequest: (() -> Void)?
  var created: [ImportDraft] = []
  var createFailure: (any Error)?

  var session = ImportFixture.session()
  /// Every session call, in the order it was made.
  var calls: [String] = []
  var chunkContents: [String] = []
  /// Sequences whose next upload fails once.
  var failingSequences: Set<Int> = []
  /// The status each status read moves the session to; the last one repeats.
  var statuses: [ImportSession.Status] = [.complete]

  var settings: FamilySettings?
  var settingsReads = 0

  func fetchImports() async throws -> [ImportRecord] {
    loads += 1
    if let loadFailure { throw loadFailure }
    return imports
  }

  func fetchImport(id: UUID) async throws -> ImportDetail {
    if let loadFailure { throw loadFailure }
    guard let detail else { throw SureAPIError.notFound }
    return detail
  }

  func fetchImportRows(id: UUID, page: Int) async throws -> ImportRowPage {
    requestedRowPages.append(page)
    if let rowsFailure { throw rowsFailure }
    guard let rows = rowPages[page] else { throw SureAPIError.notFound }
    return rows
  }

  func checkImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportCheck {
    destinations.append(destination)
    onRequest?()
    checkedDrafts.append(draft)
    if let checkFailure { throw checkFailure }
    return checks.count > 1 ? checks.removeFirst() : checks[0]
  }

  func createImport(_ draft: ImportDraft, destination: UploadDestination) async throws -> ImportDetail {
    destinations.append(destination)
    onRequest?()
    if let createFailure { throw createFailure }
    created.append(draft)
    return ImportFixture.detail()
  }

  func openImportSession(clientSessionID: String, expectedChunks: Int, destination: UploadDestination) async throws -> ImportSession {
    destinations.append(destination)
    onRequest?()
    calls.append("open \(clientSessionID) \(expectedChunks)")
    return session
  }

  func fetchImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession {
    destinations.append(destination)
    onRequest?()
    calls.append("status")
    session.status = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
    return session
  }

  func uploadImportChunk(sessionID: UUID, sequence: Int, clientChunkID: String, content: String, destination: UploadDestination) async throws -> ImportSession {
    destinations.append(destination)
    onRequest?()
    calls.append("chunk \(sequence) \(clientChunkID)")
    if failingSequences.remove(sequence) != nil { throw SureAPIError.transport }
    chunkContents.append(content)
    session.uploadedSequences.append(sequence)
    return session
  }

  func publishImportSession(id: UUID, destination: UploadDestination) async throws -> ImportSession {
    destinations.append(destination)
    onRequest?()
    calls.append("publish")
    session.status = .importing
    return session
  }

  func fetchFamilySettings() async throws -> FamilySettings {
    settingsReads += 1
    guard let settings else { throw SureAPIError.forbidden }
    return settings
  }
}

struct ImportFileReaderFake: ImportFileReading {
  var file: ImportFile?
  var failure: ImportFileFailure = .unreadable

  func read(_ url: URL) async throws -> ImportFile {
    guard let file else { throw failure }
    return file
  }
}

/// Stands in for waiting: it records how long each wait would have been.
@MainActor
final class TransferSleepRecorder {
  var delays: [Duration] = []
  var beforeEachSleep: (() -> Void)?

  func policy(attempts: Int = 3) -> TransferPollingPolicy {
    TransferPollingPolicy(maximumAttempts: attempts, delay: .seconds(1), backoffMultiplier: 2, maximumDelay: .seconds(3)) { delay in
      await self.record(delay)
      try Task.checkCancellation()
    }
  }

  private func record(_ delay: Duration) {
    delays.append(delay)
    beforeEachSleep?()
  }
}
