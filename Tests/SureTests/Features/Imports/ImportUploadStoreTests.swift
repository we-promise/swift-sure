import Foundation
import SureKit
import Testing
@testable import Sure

@MainActor
@Suite("Import upload store")
struct ImportUploadStoreTests {
  private let url = URL(fileURLWithPath: "/picked")
  private let csv = ImportFile(name: "bank.csv", content: "Date,Amount,Description\n2026-01-02,-4.50,Cafe\n")
  private let export = ImportFile(name: "all.ndjson", content: "{\"n\":1}\n{\"n\":2}\n{\"n\":3}\n")

  @Test("Picking a file cannot send personal content before sharing is confirmed")
  func localOnlyUntilConsent() async {
    let client = ImportsClientFake()
    client.checks = [ImportFixture.check(headers: ["Date", "Amount", "Description"])]
    let store = makeStore(client, file: csv)
    await store.pick(url)
    #expect(store.kind == .transactions)
    #expect(client.checkedDrafts.isEmpty)
    #expect(!store.canCheck)
    #expect(!store.canImport)
    await store.runCheck()
    await store.send()
    #expect(client.checkedDrafts.isEmpty)
    #expect(client.created.isEmpty)
    #expect(client.calls.isEmpty)
  }

  @Test("A multipart export still requires sharing consent even without preflight")
  func largeExportNeedsConsent() async {
    let client = ImportsClientFake()
    let line = String(repeating: "x", count: 1024 * 1024 - 1) + "\n"
    let large = ImportFile(name: "all.ndjson", content: String(repeating: line, count: 11))
    let store = makeStore(client, file: large)
    await store.pick(url)
    #expect(store.skipsCheck)
    #expect(!store.canImport)
    await store.send()
    #expect(client.calls.isEmpty)
    let chunks = client.chunkContents.count
    #expect(chunks == 0)
  }

  @Test("A demo or private file requires its own approval before either check and a separate Import",
    arguments: [SureDemoServer.baseURL, ImportFixture.destination.serverURL])
  func sharingIsPerFile(_ server: URL) async throws {
    let destination = UploadDestination(serverURL: server, connectionID: "original")
    let client = ImportsClientFake()
    client.checks = [ImportFixture.check(headers: ["Date", "Amount", "Description"])]
    let store = makeStore(client, file: csv, destination: { destination })
    await store.pick(url)
    let cancelled = try #require(store.pendingReview)
    #expect(cancelled.destination == destination)
    #expect(cancelled.destination.isPublicDemo == (server == SureDemoServer.baseURL))
    store.discard()
    #expect(store.file == nil && !store.canImport)
    await store.pick(url)
    await store.confirmSharing(cancelled)
    #expect(client.checkedDrafts.isEmpty)
    let current = try #require(store.pendingReview)
    await store.confirmSharing(current)
    #expect(client.checkedDrafts.map(\.content) == [csv.content, csv.content])
    #expect(client.created.isEmpty)
    #expect(store.canImport)
    await store.send()
    #expect(client.created.map(\.content) == [csv.content])
    #expect(client.destinations == [destination, destination, destination])
    await store.pick(url)
    #expect(!store.canImport && !store.canCheck && store.pendingReview != nil)
    await store.send()
    #expect(client.created.count == 1)
  }

  @Test("A changed connection or lost permission cancels a pending review or an already checked file",
    arguments: ["demo-private", "private-demo", "new-family", "expired"], [true, false])
  func changedDestination(_ change: String, afterCheck: Bool) async throws {
    let demo = UploadDestination(serverURL: SureDemoServer.baseURL, connectionID: "demo")
    let other = UploadDestination(serverURL: ImportFixture.destination.serverURL, connectionID: "other")
    var live: UploadDestination? = change == "demo-private" ? demo : ImportFixture.destination
    let client = ImportsClientFake()
    let store = makeStore(client, file: csv, destination: { live })
    await store.pick(url)
    let review = try #require(store.pendingReview)
    if afterCheck { await store.confirmSharing(review) }
    live = switch change {
    case "demo-private": ImportFixture.destination
    case "private-demo": demo
    case "new-family": other
    default: nil
    }
    #expect(!store.canCheck && !store.canImport)
    await store.confirmSharing(review)
    await store.send()
    #expect(store.file == nil && store.check == nil && store.errorMessage != nil)
    live = review.destination
    await store.confirmSharing(review)
    #expect(client.checkedDrafts.count == (afterCheck ? 1 : 0))
    #expect(client.created.isEmpty && client.calls.isEmpty)
  }

  @Test("Changing server during column matching prevents the second check")
  func changedWhileChecking() async {
    var live = UploadDestination(serverURL: SureDemoServer.baseURL, connectionID: "demo")
    let client = ImportsClientFake()
    client.checks = [ImportFixture.check(headers: ["Date", "Amount", "Description"])]
    client.onRequest = { live = ImportFixture.destination }
    let store = makeStore(client, file: csv, destination: { live })
    await pickAndShare(store)
    #expect(client.checkedDrafts.count == 1)
    #expect(store.file == nil && store.check == nil && store.headers.isEmpty && !store.canImport)
    #expect(client.created.isEmpty)
  }

  @Test("A session switch while opening or uploading a part stops later parts and publishing", arguments: [0, 1, 3])
  func switchedDuringMultipart(_ cutoff: Int) async {
    var live = UploadDestination(serverURL: SureDemoServer.baseURL, connectionID: "demo")
    let original = live
    let client = ImportsClientFake()
    let store = makeStore(client, file: export, chunkBytes: 8, destination: { live })
    await pickAndShare(store)
    var sent = 0
    client.onRequest = {
      if sent == cutoff { live = ImportFixture.destination }
      sent += 1
    }
    await store.send()
    #expect(client.chunkContents.count == cutoff)
    #expect(!client.calls.contains("publish"))
    #expect(client.destinations.allSatisfy { $0 == original })
    #expect(store.outcome == nil && store.file == nil)
  }

  @Test("Confirming a CSV asks Sure to check it, matches its columns, and checks again")
  func pickCSV() async {
    let client = ImportsClientFake()
    client.checks = [
      ImportFixture.check(valid: false, headers: ["Date", "Amount", "Description"]),
      ImportFixture.check(valid: true, headers: ["Date", "Amount", "Description"])
    ]
    let store = makeStore(client, file: csv)
    #expect(!store.canImport)
    await pickAndShare(store)

    #expect(store.kind == .transactions)
    #expect(store.headers == ["Date", "Amount", "Description"])
    #expect(store.columns.date == "Date" && store.columns.amount == "Amount" && store.columns.name == "Description")
    #expect(client.checkedDrafts.count == 2)
    #expect(client.checkedDrafts[0].columns == ImportDraft.Columns())
    #expect(client.checkedDrafts[1].columns.amount == "Amount")
    #expect(store.check?.isValid == true)
    #expect(store.canImport)
    #expect(!store.isBusy)
    #expect(client.created.isEmpty)
  }

  @Test("Changing a setting discards Sure's answer until the file is checked again")
  func settingsInvalidate() async {
    let client = ImportsClientFake()
    let store = makeStore(client, file: csv)
    await pickAndShare(store)
    #expect(store.canImport)

    store.signage = .inflowsNegative
    #expect(store.check == nil)
    #expect(!store.canImport)
    #expect(store.canCheck)

    await store.runCheck()
    #expect(store.canImport)
    #expect(client.checkedDrafts.last?.signage == .inflowsNegative)
    // Going back to settings Sure has not answered for is not accepted either.
    store.signage = nil
    #expect(!store.canImport)
  }

  @Test("A file Sure finds fault with cannot be imported")
  func invalid() async {
    let client = ImportsClientFake()
    client.checks = [ImportFixture.check(valid: false)]
    let store = makeStore(client, file: csv)
    await pickAndShare(store)
    #expect(store.check?.isValid == false)
    #expect(!store.canImport)
    await store.send()
    #expect(client.created.isEmpty)
  }

  @Test("A file that cannot be read, is too large, or that Sure cannot check says why")
  func pickFailures() async {
    let unreadable = makeStore(ImportsClientFake(), file: nil)
    await unreadable.pick(url)
    #expect(unreadable.errorMessage?.isEmpty == false)
    #expect(unreadable.file == nil)

    let huge = ImportFile(name: "huge.csv", content: String(repeating: "a", count: ImportDraft.maximumBytes + 1))
    let client = ImportsClientFake()
    let tooLarge = makeStore(client, file: huge)
    await tooLarge.pick(url)
    #expect(tooLarge.errorMessage?.isEmpty == false)
    #expect(tooLarge.file == nil)
    #expect(client.checkedDrafts.isEmpty)

    let refusing = ImportsClientFake()
    refusing.checkFailure = SureAPIError.validation
    let unchecked = makeStore(refusing, file: csv)
    await pickAndShare(unchecked)
    #expect(unchecked.errorMessage?.isEmpty == false)
    #expect(unchecked.check == nil && !unchecked.canImport && unchecked.canCheck)
  }

  @Test("Importing a CSV sends it with its settings and reports that Sure has started")
  func sendCSV() async {
    let client = ImportsClientFake()
    client.checks = [ImportFixture.check(rows: 1)]
    var reloaded = 0
    let store = makeStore(client, file: csv, didImport: { reloaded += 1 })
    await pickAndShare(store)
    store.accountID = ImportFixture.account
    store.columns.date = "Date"
    await store.runCheck()
    #expect(store.confirmationMessage.contains("1 row"))
    await store.send()

    #expect(client.created.count == 1)
    #expect(client.created.first?.accountID == ImportFixture.account)
    #expect(client.created.first?.columns.date == "Date")
    #expect(client.created.first?.content == csv.content)
    #expect(store.outcome == .started(ImportFixture.detail()))
    #expect(reloaded == 1)
    // Done: the same file is not sent twice.
    #expect(!store.canImport)
    await store.send()
    #expect(client.created.count == 1)
  }

  @Test("A refused import says why, keeps the file, and still reloads the list")
  func sendRefused() async {
    let client = ImportsClientFake()
    client.createFailure = SureAPIError.forbidden
    var reloaded = 0
    let store = makeStore(client, file: csv, didImport: { reloaded += 1 })
    await pickAndShare(store)
    await store.send()

    #expect(store.outcome == nil)
    #expect(store.errorMessage?.isEmpty == false)
    #expect(store.file == csv)
    #expect(store.canImport)
    #expect(reloaded == 1)
  }

  @Test("A Sure export goes up in ordered parts under one key, is published, then watched")
  func sendInParts() async {
    let client = ImportsClientFake()
    client.statuses = [.importing, .complete]
    let recorder = TransferSleepRecorder()
    // Each line is 8 bytes with its line break, so each part holds one line.
    let store = makeStore(client, file: export, recorder: recorder, chunkBytes: 8)
    await pickAndShare(store)
    #expect(store.kind == .sure)
    #expect(client.checkedDrafts.first?.kind == .sure)
    await store.send()

    let key = ImportFixture.key.uuidString.lowercased()
    #expect(client.calls == [
      "open \(key) 3", "chunk 1 \(key)-1", "chunk 2 \(key)-2", "chunk 3 \(key)-3", "publish", "status", "status"
    ])
    #expect(client.chunkContents == ["{\"n\":1}\n", "{\"n\":2}\n", "{\"n\":3}\n"])
    #expect(recorder.delays == [.seconds(1), .seconds(2)])
    #expect(store.outcome == .session(ImportFixture.session(.complete, uploaded: [1, 2, 3])))
    #expect(store.activity == nil)
  }

  @Test("Sending again after a failed part reopens the same session and sends only what is missing")
  func resume() async {
    let client = ImportsClientFake()
    client.failingSequences = [2]
    let store = makeStore(client, file: export, chunkBytes: 8)
    await pickAndShare(store)
    await store.send()

    #expect(store.outcome == nil)
    #expect(store.errorMessage?.isEmpty == false)
    #expect(!client.calls.contains("publish"))
    #expect(store.canImport)

    client.calls = []
    await store.send()
    let key = ImportFixture.key.uuidString.lowercased()
    #expect(client.calls == ["open \(key) 3", "chunk 2 \(key)-2", "chunk 3 \(key)-3", "publish", "status"])
    #expect(client.chunkContents == ["{\"n\":1}\n", "{\"n\":2}\n", "{\"n\":3}\n"])
    #expect(store.outcome == .session(ImportFixture.session(.complete, uploaded: [1, 2, 3])))
  }

  @Test("A session Sure already published is only watched")
  func alreadyPublished() async {
    let client = ImportsClientFake()
    client.session = ImportFixture.session(.importing, uploaded: [1, 2, 3])
    let store = makeStore(client, file: export, chunkBytes: 8)
    await pickAndShare(store)
    await store.send()
    let key = ImportFixture.key.uuidString.lowercased()
    #expect(client.calls == ["open \(key) 3", "status"])
  }

  @Test("Watching stops after the allowed number of tries and says the import is still running")
  func pollingIsBounded() async {
    let client = ImportsClientFake()
    client.statuses = [.importing]
    let recorder = TransferSleepRecorder()
    let store = makeStore(client, file: export, recorder: recorder)
    await pickAndShare(store)
    await store.send()

    #expect(client.calls.filter { $0 == "status" }.count == 3)
    #expect(recorder.delays == [.seconds(1), .seconds(2), .seconds(3)])
    #expect(store.outcome == .session(ImportFixture.session(.importing, uploaded: [1])))
    #expect(store.errorMessage == nil)
  }

  @Test("A Sure export too large to check in one piece skips the check and can still be sent")
  func largeExport() async {
    let line = String(repeating: "x", count: 1024 * 1024 - 1) + "\n"
    let big = ImportFile(name: "all.jsonl", content: String(repeating: line, count: 11))
    let client = ImportsClientFake()
    let store = makeStore(client, file: big)
    await pickAndShare(store)

    #expect(store.skipsCheck)
    #expect(client.checkedDrafts.isEmpty)
    #expect(store.canImport && !store.canCheck)
    await store.send()
    // 11 MB in 8 MB parts.
    #expect(client.calls.prefix(4).map { $0.split(separator: " ").first.map(String.init) } == ["open", "chunk", "chunk", "publish"])
    #expect(client.chunkContents.allSatisfy { $0.utf8.count <= ImportDraft.chunkBytes })
    #expect(client.chunkContents.joined() == big.content)
  }

  @Test("Column names are matched whatever their case, and unknown ones are left alone")
  func guessColumns() {
    let columns = ImportUploadStore.guessColumns(from: ["  DATE ", "Value", "Payee", "Other"])
    #expect(columns.date == "  DATE ")
    #expect(columns.amount == "Value")
    #expect(columns.name == "Payee")
    #expect(columns.category == nil && columns.currency == nil)
  }

  private func pickAndShare(_ store: ImportUploadStore) async {
    await store.pick(url)
    guard let review = store.pendingReview else { Issue.record("Missing review"); return }
    await store.confirmSharing(review)
  }

  private func makeStore(
    _ client: ImportsClientFake, file: ImportFile?, recorder: TransferSleepRecorder? = nil,
    chunkBytes: Int = ImportDraft.chunkBytes,
    destination: @escaping () -> UploadDestination? = { ImportFixture.destination },
    didImport: @escaping () async -> Void = { }
  ) -> ImportUploadStore {
    ImportUploadStore(
      client: client, reader: ImportFileReaderFake(file: file), destination: destination,
      polling: (recorder ?? TransferSleepRecorder()).policy(),
      makeID: { ImportFixture.key }, chunkBytes: chunkBytes, didImport: didImport
    )
  }
}
