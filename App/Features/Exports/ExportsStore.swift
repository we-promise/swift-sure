import Foundation
import Observation

/// The family's full data exports: ask for one, watch it get ready, fetch
/// the file and hand it to the share sheet.
@MainActor
@Observable
final class ExportsStore {
  enum State: Equatable {
    case idle
    case loading
    case loaded([DataExport])
    case failed(String)
  }

  /// A downloaded export waiting to be shared.
  struct DownloadedFile: Equatable {
    var exportID: UUID
    var url: URL
  }

  private(set) var state: State = .idle
  private(set) var isRequesting = false
  /// The export being asked about until it is ready.
  private(set) var watching: UUID?
  /// True when the app stopped asking before the export was ready.
  private(set) var gaveUpWatching = false
  private(set) var downloading: UUID?
  private(set) var file: DownloadedFile?
  var actionError: String?

  private let client: any ExportsClient
  private let files: any ExportFileStoring
  private let polling: TransferPollingPolicy
  private var generation = 0
  private var watchTask: Task<Void, Never>?
  /// The removal of downloaded files started by the last `reset()`.
  private(set) var cleanupTask: Task<Void, Never>?

  init(client: any ExportsClient, files: any ExportFileStoring, polling: TransferPollingPolicy = .live) {
    self.client = client
    self.files = files
    self.polling = polling
  }

  var exports: [DataExport] {
    if case .loaded(let exports) = state { return exports }
    return []
  }

  /// Forgets everything and removes any downloaded file, for when the Sure
  /// session changes.
  func reset() {
    generation &+= 1
    stopWatching()
    state = .idle
    isRequesting = false
    downloading = nil
    actionError = nil
    file = nil
    cleanupTask = Task { [files] in await files.removeAll() }
  }

  func load() async {
    let request = generation
    let hadList = if case .loaded = state { true } else { false }
    if !hadList { state = .loading }
    do {
      let exports = try await client.fetchExports()
      guard request == generation else { return }
      state = .loaded(exports.sorted { $0.createdAt > $1.createdAt })
    } catch {
      guard request == generation else { return }
      let failure = DataTransferFailure(error, during: .reading)
      if failure.isCancellation {
        if !hadList { state = .idle }
      } else if !hadList {
        state = .failed(failure.message)
      }
    }
  }

  /// The newest export that is still being prepared, if any.
  var unfinished: DataExport? { exports.first { !$0.isFinished } }

  /// Asks Sure for a new export, then watches it until it is ready.
  func requestExport() async {
    guard !isRequesting else { return }
    let request = generation
    isRequesting = true
    actionError = nil
    let created: DataExport
    do {
      created = try await client.requestExport()
    } catch {
      isRequesting = false
      let failure = DataTransferFailure(error, during: .exporting)
      if !failure.isCancellation, request == generation { actionError = failure.message }
      return
    }
    isRequesting = false
    guard request == generation else { return }
    put(created)
    await watch(created.id)
  }

  /// Asks about one export until it is ready or has failed, at most as often
  /// and as long as the polling policy allows. Watching another export, or
  /// `stopWatching()`, ends it at once.
  func watch(_ id: UUID) async {
    watchTask?.cancel()
    let request = generation
    let task = Task { await poll(id, request: request) }
    watchTask = task
    await task.value
  }

  func stopWatching() {
    watchTask?.cancel()
    watchTask = nil
    watching = nil
  }

  private func poll(_ id: UUID, request: Int) async {
    watching = id
    gaveUpWatching = false
    defer { if watching == id, request == generation { watching = nil } }
    var attempt = 1
    while attempt <= polling.maximumAttempts {
      do {
        try await polling.sleep(polling.delay(beforeAttempt: attempt))
        try Task.checkCancellation()
        let export = try await client.fetchExport(id: id)
        guard request == generation, !Task.isCancelled else { return }
        put(export)
        if export.isFinished { return }
      } catch {
        guard request == generation else { return }
        let failure = DataTransferFailure(error, during: .reading)
        if !failure.isCancellation { actionError = failure.message }
        return
      }
      attempt += 1
    }
    gaveUpWatching = true
  }

  /// Fetches the finished file and keeps it in a temporary place for sharing.
  /// Any file fetched earlier is removed first.
  func download(_ export: DataExport) async {
    guard downloading == nil else { return }
    let request = generation
    downloading = export.id
    actionError = nil
    defer { if request == generation { downloading = nil } }
    await discardFile()
    let data: Data
    do {
      data = try await client.downloadExport(id: export.id)
    } catch {
      guard request == generation else { return }
      let failure = DataTransferFailure(error, during: .downloading)
      if !failure.isCancellation { actionError = failure.message }
      return
    }
    guard request == generation else { return }
    do {
      let url = try await files.save(data, named: export.filename)
      guard request == generation else {
        await files.remove(url)
        return
      }
      file = DownloadedFile(exportID: export.id, url: url)
    } catch {
      guard request == generation else { return }
      actionError = String(localized: "The export couldn’t be saved on this device.")
    }
  }

  /// Removes the downloaded file once it is no longer needed.
  func discardFile() async {
    guard let file else { return }
    self.file = nil
    await files.remove(file.url)
  }

  private func put(_ export: DataExport) {
    var list = exports
    if let index = list.firstIndex(where: { $0.id == export.id }) {
      list[index] = export
    } else {
      list.insert(export, at: 0)
    }
    state = .loaded(list)
  }
}
