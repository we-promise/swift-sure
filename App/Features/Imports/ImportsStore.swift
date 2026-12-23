import Foundation
import Observation

/// The imports a Sure server holds, and the way in to starting a new one.
@MainActor
@Observable
final class ImportsStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded([ImportRecord])
    case failed(String)
  }

  private(set) var state: State = .idle
  /// The family's date format, offered first when a CSV is imported. Nil
  /// until Sure has said, or when it would not.
  private(set) var familyDateFormat: String?

  private let client: any ImportsClient
  private let settings: any FamilySettingsClient
  private let reader: any ImportFileReading
  private let destination: () -> UploadDestination?
  private let accountsProvider: () -> [FinanceAccount]
  private let polling: TransferPollingPolicy
  private let makeID: () -> UUID
  private let chunkBytes: Int
  private var generation = 0

  init(
    client: any ImportsClient,
    settings: any FamilySettingsClient,
    reader: any ImportFileReading,
    destination: @escaping () -> UploadDestination?,
    accounts: @escaping () -> [FinanceAccount] = { [] },
    polling: TransferPollingPolicy = .live,
    makeID: @escaping () -> UUID = { UUID() },
    chunkBytes: Int = ImportDraft.chunkBytes
  ) {
    self.client = client
    self.settings = settings
    self.reader = reader
    self.destination = destination
    accountsProvider = accounts
    self.polling = polling
    self.makeID = makeID
    self.chunkBytes = chunkBytes
  }

  var imports: [ImportRecord] {
    if case .loaded(let imports) = state { return imports }
    return []
  }

  /// Forgets everything, for when the Sure session changes.
  func reset() {
    generation &+= 1
    state = .idle
    familyDateFormat = nil
  }

  func load() async {
    let request = generation
    let hadList = if case .loaded = state { true } else { false }
    if !hadList { state = .loading }
    do {
      let imports = try await client.fetchImports()
      guard request == generation else { return }
      state = .loaded(imports.sorted { $0.createdAt > $1.createdAt })
    } catch {
      guard request == generation else { return }
      let failure = DataTransferFailure(error, during: .reading)
      if failure.isCancellation {
        if !hadList { state = .idle }
      } else if !hadList {
        // A failed refresh keeps the list already shown.
        state = .failed(failure.message)
      }
      return
    }
    // The date format is a convenience; imports work without it.
    if familyDateFormat == nil, let family = try? await settings.fetchFamilySettings(), request == generation {
      familyDateFormat = family.dateFormat
    }
  }

  func makeDetail(for record: ImportRecord) -> ImportDetailStore {
    ImportDetailStore(importID: record.id, client: client)
  }

  /// A new upload. When it goes through, the list is loaded again.
  func makeUpload() -> ImportUploadStore {
    let request = generation
    return ImportUploadStore(
      client: client,
      reader: reader,
      destination: { [weak self] in
        guard let self, self.generation == request else { return nil }
        return self.destination()
      },
      accounts: accountsProvider().sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending },
      familyDateFormat: familyDateFormat,
      polling: polling,
      makeID: makeID,
      chunkBytes: chunkBytes,
      didImport: { [weak self] in
        guard let self, self.generation == request else { return }
        await self.load()
      }
    )
  }
}
