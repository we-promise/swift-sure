import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Imports store")
struct ImportsStoreTests {
  @Test("Loading lists imports newest first and picks up the family's date format")
  func load() async {
    let client = ImportsClientFake()
    client.imports = [ImportFixture.record(1), ImportFixture.record(3), ImportFixture.record(2)]
    client.settings = ImportFixture.settings
    let store = makeStore(client)
    #expect(store.state == .idle)
    await store.load()

    #expect(store.imports.map(\.id) == [3, 2, 1].map(ImportFixture.id))
    #expect(store.familyDateFormat == "%d.%m.%Y")
    await store.load()
    #expect(client.settingsReads == 1)
  }

  @Test("No imports is an empty list, and settings that cannot be read do not matter")
  func empty() async {
    let client = ImportsClientFake()
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .loaded([]))
    #expect(store.familyDateFormat == nil)
  }

  @Test("A first load that fails shows the failure; a later one keeps what is shown")
  func failures() async {
    let client = ImportsClientFake()
    client.loadFailure = SureAPIError.server(500)
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .failed(DataFailure.server.localizedDescription))

    client.loadFailure = nil
    client.imports = [ImportFixture.record(1)]
    await store.load()
    client.loadFailure = SureAPIError.transport
    await store.load()
    #expect(store.imports.count == 1)

    store.reset()
    #expect(store.state == .idle)
    #expect(store.familyDateFormat == nil)
  }

  @Test("A cancelled first load goes back to idle, so it is tried again")
  func cancelled() async {
    let client = ImportsClientFake()
    client.loadFailure = CancellationError()
    let store = makeStore(client)
    await store.load()
    #expect(store.state == .idle)
  }

  @Test("An upload starts with the family's date format and reloads the list when it goes through")
  func upload() async {
    let client = ImportsClientFake()
    client.settings = ImportFixture.settings
    let reader = ImportFileReaderFake(file: ImportFile(name: "bank.csv", content: "Date,Amount\n2026-01-02,-4.50\n"))
    let store = makeStore(client, reader: reader)
    await store.load()
    let loads = client.loads

    let upload = store.makeUpload()
    #expect(upload.dateFormat == "%d.%m.%Y")
    await upload.pick(URL(fileURLWithPath: "/bank.csv"))
    guard let review = upload.pendingReview else { Issue.record("Missing sharing review"); return }
    await upload.confirmSharing(review)
    await upload.send()
    #expect(client.created.count == 1)
    #expect(client.loads == loads + 1)
  }

  @Test("Reset invalidates an open sharing screen even if the old address is restored")
  func resetUpload() async throws {
    let client = ImportsClientFake()
    let reader = ImportFileReaderFake(file: ImportFile(name: "sample.csv", content: "Date,Amount\n2026-01-02,1\n"))
    let store = makeStore(client, reader: reader)
    let upload = store.makeUpload()
    await upload.pick(URL(fileURLWithPath: "/sample.csv"))
    let review = try #require(upload.pendingReview)
    store.reset()
    await upload.confirmSharing(review)
    #expect(client.checkedDrafts.isEmpty && !upload.hasDestination)
    #expect(upload.file == nil)
  }

  private func makeStore(_ client: ImportsClientFake, reader: ImportFileReaderFake = ImportFileReaderFake()) -> ImportsStore {
    ImportsStore(client: client, settings: client, reader: reader, destination: { ImportFixture.destination },
      polling: TransferSleepRecorder().policy(),
      makeID: { ImportFixture.key })
  }
}
