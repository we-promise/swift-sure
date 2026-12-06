import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Exports store")
struct ExportsStoreTests {
  @Test("Loading lists exports newest first")
  func load() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1), ExportFixture.export(3, .processing), ExportFixture.export(2)]
    let store = makeStore(client)
    #expect(store.state == .idle)
    await store.load()

    #expect(store.exports.map(\.id) == [3, 2, 1].map(ExportFixture.id))
    #expect(store.unfinished?.id == ExportFixture.id(3))
  }

  @Test("No exports is an empty list")
  func empty() async {
    let store = makeStore(ExportsClientFake())
    await store.load()
    #expect(store.state == .loaded([]))
    #expect(store.unfinished == nil)
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = ExportsClientFake()
    client.loadFailure = SureAPIError.forbidden
    let store = makeStore(client)
    await store.load()
    if case .failed(let message) = store.state { #expect(!message.isEmpty) } else { Issue.record("Expected a failure") }

    client.loadFailure = nil
    client.exports = [ExportFixture.export(1)]
    await store.load()
    client.loadFailure = SureAPIError.transport
    await store.load()
    #expect(store.exports.count == 1)
  }

  @Test("Asking for an export lists it at once and watches it until it is ready")
  func request() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1)]
    client.statuses = [.processing, .completed]
    let recorder = TransferSleepRecorder()
    let store = makeStore(client, recorder: recorder)
    await store.load()
    await store.requestExport()

    #expect(client.requests == 1)
    #expect(store.exports.map(\.id) == [ExportFixture.id(9), ExportFixture.id(1)])
    #expect(store.exports.first?.status == .completed)
    #expect(client.statusReads == [ExportFixture.id(9), ExportFixture.id(9)])
    #expect(recorder.delays == [.seconds(1), .seconds(2)])
    #expect(store.watching == nil)
    #expect(!store.isRequesting && !store.gaveUpWatching)
    #expect(store.actionError == nil)
  }

  @Test("A refused request says why and lists nothing new")
  func requestRefused() async {
    let client = ExportsClientFake()
    client.requestFailure = SureAPIError.forbidden
    let store = makeStore(client)
    await store.load()
    await store.requestExport()

    #expect(store.actionError?.isEmpty == false)
    #expect(store.exports.isEmpty)
    #expect(client.statusReads.isEmpty)
    #expect(!store.isRequesting)
  }

  @Test("Watching stops after the allowed number of tries and says so")
  func watchingIsBounded() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1, .pending)]
    client.statuses = [.processing]
    let recorder = TransferSleepRecorder()
    let store = makeStore(client, recorder: recorder)
    await store.load()
    await store.watch(ExportFixture.id(1))

    #expect(client.statusReads.count == 3)
    #expect(recorder.delays == [.seconds(1), .seconds(2), .seconds(3)])
    #expect(store.gaveUpWatching)
    #expect(store.watching == nil)
    #expect(store.exports.first?.status == .processing)
  }

  @Test("Watching that is stopped asks nothing more and reports no error")
  func watchingIsCancellable() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1, .pending)]
    let recorder = TransferSleepRecorder()
    let store = makeStore(client, recorder: recorder)
    await store.load()
    recorder.beforeEachSleep = { store.stopWatching() }
    await store.watch(ExportFixture.id(1))

    #expect(client.statusReads.isEmpty)
    #expect(recorder.delays.count == 1)
    #expect(store.actionError == nil)
    #expect(store.watching == nil)
    #expect(!store.gaveUpWatching)
  }

  @Test("A status that cannot be read stops the watch and says why")
  func watchingFailure() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1, .pending)]
    client.statusFailure = SureAPIError.notFound
    let store = makeStore(client)
    await store.load()
    await store.watch(ExportFixture.id(1))

    #expect(client.statusReads.count == 1)
    #expect(store.actionError?.isEmpty == false)
    #expect(store.watching == nil)
  }

  @Test("A download is kept under Sure's file name, replaces the one before, and is removed when done")
  func download() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1), ExportFixture.export(2)]
    let files = ExportFileStoreFake()
    let store = makeStore(client, files: files)
    await store.load()

    await store.download(ExportFixture.export(1))
    let first = await files.saved
    #expect(first.map(\.name) == ["sure_export_1.zip"])
    #expect(first.first?.data == Data([1, 2, 3]))
    #expect(store.file?.exportID == ExportFixture.id(1))
    #expect(store.downloading == nil)

    await store.download(ExportFixture.export(2))
    #expect(store.file?.exportID == ExportFixture.id(2))
    #expect(await files.removed == [ExportFileStoreFake.url(1)])

    await store.discardFile()
    #expect(store.file == nil)
    #expect(await files.removed == [ExportFileStoreFake.url(1), ExportFileStoreFake.url(2)])
  }

  @Test("A download that fails, or cannot be saved, says why and keeps no file")
  func downloadFailures() async {
    let client = ExportsClientFake()
    let files = ExportFileStoreFake()
    let store = makeStore(client, files: files)

    client.downloadFailure = SureAPIError.unexpectedStatus(409)
    await store.download(ExportFixture.export(1))
    #expect(store.actionError == String(localized: "This export isn’t ready yet."))
    #expect(store.file == nil)

    client.downloadFailure = nil
    await files.failSaving()
    await store.download(ExportFixture.export(1))
    #expect(store.actionError == String(localized: "The export couldn’t be saved on this device."))
    #expect(store.file == nil)
    #expect(store.downloading == nil)
  }

  @Test("A session change forgets everything and removes downloaded files")
  func reset() async {
    let client = ExportsClientFake()
    client.exports = [ExportFixture.export(1)]
    let files = ExportFileStoreFake()
    let store = makeStore(client, files: files)
    await store.load()
    await store.download(ExportFixture.export(1))

    store.reset()
    await store.cleanupTask?.value
    #expect(store.state == .idle)
    #expect(store.file == nil)
    #expect(await files.removedAll == 1)
  }

  private func makeStore(
    _ client: ExportsClientFake, files: ExportFileStoreFake = ExportFileStoreFake(), recorder: TransferSleepRecorder? = nil
  ) -> ExportsStore {
    ExportsStore(client: client, files: files, polling: (recorder ?? TransferSleepRecorder()).policy())
  }
}

private enum ExportFixture {
  static func id(_ number: Int) -> UUID {
    UUID(uuidString: "00000000-0000-4000-8000-\(String(format: "%012d", number))")!
  }

  static func export(_ number: Int, _ status: DataExport.Status = .completed) -> DataExport {
    let date = Date(timeIntervalSince1970: 1_790_000_000 + Double(number) * 86_400)
    return DataExport(
      id: id(number), status: status, filename: "sure_export_\(number).zip", isDownloadable: status == .completed,
      byteSize: status == .completed ? 3 : nil, createdAt: date, updatedAt: date
    )
  }
}

@MainActor
private final class ExportsClientFake: ExportsClient {
  var exports: [DataExport] = []
  var loadFailure: (any Error)?
  var requests = 0
  var requestFailure: (any Error)?
  /// The status each status read reports; the last one repeats.
  var statuses: [DataExport.Status] = [.completed]
  var statusReads: [UUID] = []
  var statusFailure: (any Error)?
  var downloadFailure: (any Error)?

  func fetchExports() async throws -> [DataExport] {
    if let loadFailure { throw loadFailure }
    return exports
  }

  func fetchExport(id: UUID) async throws -> DataExport {
    statusReads.append(id)
    if let statusFailure { throw statusFailure }
    let status = statuses.count > 1 ? statuses.removeFirst() : statuses[0]
    var export = ExportFixture.export(9, status)
    export.id = id
    return export
  }

  func requestExport() async throws -> DataExport {
    if let requestFailure { throw requestFailure }
    requests += 1
    return ExportFixture.export(9, .pending)
  }

  func downloadExport(id: UUID) async throws -> Data {
    if let downloadFailure { throw downloadFailure }
    return Data([1, 2, 3])
  }
}

private actor ExportFileStoreFake: ExportFileStoring {
  struct Saved: Equatable {
    var name: String
    var data: Data
  }

  private(set) var saved: [Saved] = []
  private(set) var removed: [URL] = []
  private(set) var removedAll = 0
  private var failsSaving = false

  static func url(_ number: Int) -> URL { URL(fileURLWithPath: "/exports/\(number)/file.zip") }

  func failSaving() { failsSaving = true }

  func save(_ data: Data, named filename: String) async throws -> URL {
    if failsSaving { throw CocoaError(.fileWriteOutOfSpace) }
    saved.append(Saved(name: filename, data: data))
    return Self.url(saved.count)
  }

  func remove(_ url: URL) async { removed.append(url) }
  func removeAll() async { removedAll += 1 }
}
