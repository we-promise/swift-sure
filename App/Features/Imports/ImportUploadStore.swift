import Foundation
import Observation

/// One file on its way into Sure: picked, checked by the server, then
/// imported once the person has confirmed it.
@MainActor
@Observable
final class ImportUploadStore {
  enum Outcome: Equatable {
    /// A CSV was uploaded and Sure has started on it.
    case started(ImportDetail)
    /// A Sure export was sent and published; this is where it stood when
    /// the app stopped asking.
    case session(ImportSession)
  }

  enum Activity: Equatable {
    case reading
    case checking
    case uploading(part: Int, of: Int)
    case starting
    case waiting
  }

  private(set) var file: ImportFile?
  private(set) var activity: Activity?
  /// True for a Sure export too large to check in one piece: Sure checks
  /// each part as it arrives instead.
  private(set) var skipsCheck = false
  private(set) var outcome: Outcome?
  var errorMessage: String?

  var accountID: UUID?
  var columns = ImportDraft.Columns()
  var dateFormat: String?
  var numberFormat: ImportDraft.NumberFormat?
  var signage: ImportDraft.Signage?
  var separator: ImportDraft.Separator?

  /// Sure's last answer, and the settings it was an answer to.
  private var lastCheck: (settings: Settings, result: ImportCheck)?

  let accounts: [FinanceAccount]
  let familyDateFormat: String?
  /// The column names of the picked CSV, as Sure read them.
  private(set) var headers: [String] = []

  private let client: any ImportsClient
  private let reader: any ImportFileReading
  private let polling: TransferPollingPolicy
  private let makeID: () -> UUID
  private let chunkBytes: Int
  private let didImport: () async -> Void
  /// Kept for the picked file, so sending it again after a failure carries
  /// on with the same session instead of opening a second one.
  private var sessionKey: String?

  private struct Settings: Equatable {
    var accountID: UUID?
    var columns: ImportDraft.Columns
    var dateFormat: String?
    var numberFormat: ImportDraft.NumberFormat?
    var signage: ImportDraft.Signage?
    var separator: ImportDraft.Separator?
  }

  private var settings: Settings {
    Settings(accountID: accountID, columns: columns, dateFormat: dateFormat,
             numberFormat: numberFormat, signage: signage, separator: separator)
  }

  /// What Sure made of the file with the settings as they are now. Nil
  /// before the first check and once any setting has changed since.
  var check: ImportCheck? {
    guard let lastCheck, lastCheck.settings == settings else { return nil }
    return lastCheck.result
  }

  init(
    client: any ImportsClient,
    reader: any ImportFileReading,
    accounts: [FinanceAccount] = [],
    familyDateFormat: String? = nil,
    polling: TransferPollingPolicy = .live,
    makeID: @escaping () -> UUID = { UUID() },
    chunkBytes: Int = ImportDraft.chunkBytes,
    didImport: @escaping () async -> Void = { }
  ) {
    self.client = client
    self.reader = reader
    self.accounts = accounts
    self.familyDateFormat = familyDateFormat
    self.polling = polling
    self.makeID = makeID
    self.chunkBytes = chunkBytes
    self.didImport = didImport
    dateFormat = familyDateFormat
  }

  var kind: ImportKind? { file?.kind }
  var isBusy: Bool { activity != nil }

  /// True once Sure has said the file is good as it is set up now.
  var canImport: Bool {
    guard file != nil, !isBusy, outcome == nil else { return false }
    return skipsCheck || check?.isValid == true
  }

  var canCheck: Bool { file != nil && !isBusy && outcome == nil && !skipsCheck && check == nil }

  /// Reads the picked file and asks Sure what it makes of it.
  func pick(_ url: URL) async {
    guard !isBusy else { return }
    activity = .reading
    errorMessage = nil
    do {
      let picked = try await reader.read(url)
      if picked.kind == .transactions, picked.content.utf8.count > ImportDraft.maximumBytes {
        throw ImportFileFailure.tooLarge
      }
      file = picked
      lastCheck = nil
      outcome = nil
      headers = []
      sessionKey = nil
      columns = ImportDraft.Columns()
      skipsCheck = picked.kind == .sure && picked.content.utf8.count > ImportDraft.maximumBytes
    } catch {
      activity = nil
      let failure = DataTransferFailure(error, during: .reading)
      if !failure.isCancellation { errorMessage = failure.message }
      return
    }
    activity = nil
    await runCheck()
  }

  /// Asks Sure what it makes of the file with the settings as they are now.
  func runCheck() async {
    guard let draft, !isBusy, !skipsCheck else { return }
    activity = .checking
    defer { activity = nil }
    errorMessage = nil
    do {
      var result = try await client.checkImport(draft)
      if draft.kind == .transactions {
        headers = result.headers
        // The first look at a CSV: match its column names to what Sure
        // needs, then ask again so the answer covers that matching.
        let guess = Self.guessColumns(from: result.headers)
        if draft.columns == ImportDraft.Columns(), guess != draft.columns {
          columns = guess
          if let guessed = self.draft { result = try await client.checkImport(guessed) }
        }
      }
      lastCheck = (settings, result)
    } catch {
      let failure = DataTransferFailure(error, during: .checkingFile)
      if !failure.isCancellation { errorMessage = failure.message }
    }
  }

  /// What the confirmation says will happen. It names nothing from the
  /// file, so nothing in it can be read as formatting.
  var confirmationMessage: String {
    guard let file else { return "" }
    switch file.kind {
    case .transactions:
      let rows = check?.rowsCount ?? 0
      let what = rows == 1 ? String(localized: "1 row") : String(localized: "\(rows) rows")
      if accountID != nil {
        return String(localized: "Sure will add \(what) from this file to the account you chose, as transactions. This changes your records, and can only be undone in Sure on the web.")
      }
      return String(localized: "Sure will add \(what) from this file as transactions. This changes your records, and can only be undone in Sure on the web.")
    case .sure:
      return String(localized: "Sure will add everything in this file to your records: accounts, transactions and the rest. This can only be undone in Sure on the web.")
    }
  }

  /// Sends the file and starts the import. Only ever called after the person
  /// has confirmed.
  func send() async {
    guard let draft, canImport else { return }
    errorMessage = nil
    defer { activity = nil }
    do {
      switch draft.kind {
      case .transactions:
        activity = .starting
        outcome = .started(try await client.createImport(draft))
      case .sure:
        outcome = .session(try await sendInParts(draft.content))
      }
    } catch {
      let failure = DataTransferFailure(error, during: .importing)
      if !failure.isCancellation { errorMessage = failure.message }
    }
    // Loaded again either way: a refused publish can still leave an upload behind.
    await didImport()
  }

  private func sendInParts(_ content: String) async throws -> ImportSession {
    let chunks = try ImportChunker.split(content, maximumBytes: chunkBytes)
    let key = sessionKey ?? makeID().uuidString.lowercased()
    sessionKey = key
    activity = .uploading(part: 1, of: chunks.count)
    var session = try await client.openImportSession(clientSessionID: key, expectedChunks: chunks.count)

    // Only a session that has not been published still takes parts.
    if session.status == .pending {
      // In order, lowest sequence first: later parts refer to earlier ones.
      for (index, chunk) in chunks.enumerated() {
        let sequence = index + 1
        guard !session.uploadedSequences.contains(sequence) else { continue }
        try Task.checkCancellation()
        activity = .uploading(part: sequence, of: chunks.count)
        session = try await client.uploadImportChunk(
          sessionID: session.id, sequence: sequence, clientChunkID: "\(key)-\(sequence)", content: chunk
        )
      }
      activity = .starting
      session = try await client.publishImportSession(id: session.id)
    }

    activity = .waiting
    var attempt = 1
    while !session.isFinished, attempt <= polling.maximumAttempts {
      try await polling.sleep(polling.delay(beforeAttempt: attempt))
      try Task.checkCancellation()
      session = try await client.fetchImportSession(id: session.id)
      attempt += 1
    }
    return session
  }

  private var draft: ImportDraft? {
    guard let file else { return nil }
    return ImportDraft(
      kind: file.kind, content: file.content, accountID: accountID, columns: columns,
      dateFormat: dateFormat, numberFormat: numberFormat, signage: signage, separator: separator
    )
  }

  /// Matches a CSV's column names to the fields Sure asks for, by the names
  /// banks commonly use. Anything not matched is left for the person to pick.
  static func guessColumns(from headers: [String]) -> ImportDraft.Columns {
    func find(_ names: [String]) -> String? {
      for name in names {
        if let match = headers.first(where: {
          $0.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(name) == .orderedSame
        }) { return match }
      }
      return nil
    }
    return ImportDraft.Columns(
      date: find(["date", "transaction date", "posted date", "booking date"]),
      amount: find(["amount", "value"]),
      name: find(["name", "description", "payee", "merchant", "memo"]),
      category: find(["category"]),
      tags: find(["tags"]),
      notes: find(["notes", "note"]),
      account: find(["account"]),
      currency: find(["currency"])
    )
  }
}
