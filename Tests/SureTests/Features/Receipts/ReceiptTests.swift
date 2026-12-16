import Foundation
import Testing
import UIKit
@testable import Sure

@MainActor
@Suite
struct ReceiptTests {
  let date = Date(timeIntervalSince1970: 1_700_000_000)
  private var photo: Data {
    UIGraphicsImageRenderer(size: CGSize(width: 64, height: 80)).pngData { context in
      UIColor.white.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 64, height: 80))
    }
  }

  @Test func savesOriginalAndFilingAcrossLaunches() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let disk = ReceiptFiles(directory: directory)
    let store = ReceiptStore(storage: disk, reader: ReceiptReader(), now: { date })
    let bytes = photo
    try await store.save(bytes)
    let receipt = try #require(store.inbox.first)
    #expect(receipt.savedAt == date)
    #expect(!receipt.isPDF)
    #expect(try await disk.original(for: receipt) == bytes)
    await #expect(throws: ReceiptFailure.duplicate) { try await store.save(bytes) }
    #expect(store.inbox.count == 1)
    let link = try #require(ReceiptActivity(connectionID: "first") { [] }.link(for: expense()))
    try await store.file(receipt, as: link)
    #expect(store.inbox.isEmpty)
    let reopened = ReceiptStore(storage: ReceiptFiles(directory: directory), reader: ReceiptReader(), now: { date })
    await reopened.load()
    let saved = try #require(reopened.filed.first)
    #expect(saved.filing == link)
    try await reopened.file(saved, as: .inbox)
    #expect(reopened.inbox == [receipt])
    try await reopened.delete(receipt)
    #expect(try await disk.list().isEmpty)
    await #expect(throws: (any Error).self) { try await disk.original(for: receipt) }
  }

  @Test func invalidFilesDoNotReachTheInbox() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let disk = ReceiptFiles(directory: directory)
    for data in [Data(), Data("%PDF-fake".utf8), Data("bad".utf8)] {
      await #expect(throws: ReceiptFailure.invalidDocument) { try await disk.save(data, at: date) }
    }
    await #expect(throws: ReceiptFailure.tooLarge) {
      try await disk.save(Data(count: Receipt.byteLimit + 1), at: date)
    }
    #expect(try await disk.list().isEmpty)
  }

  @Test func pdfPagesAreBoundedAndReadable() throws {
    func pdf(_ pages: Int) -> Data {
      UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 240, height: 320)).pdfData { context in
        for _ in 0..<pages { context.beginPage() }
      }
    }
    let document = try ReceiptDocument(pdf(2))
    #expect(document.pages == 2)
    #expect(document.isPDF)
    #expect(try document.render(page: 1, pixels: 160).height > 0)
    #expect(throws: ReceiptFailure.tooManyPages) { try ReceiptDocument(pdf(11)) }
  }

  @Test func smallPDFsFillThePreviewInsteadOfShrinkingInsideWhiteMargins() throws {
    let page = CGRect(x: 0, y: 0, width: 90, height: 120)
    let data = UIGraphicsPDFRenderer(bounds: page).pdfData { renderer in
      renderer.beginPage()
      renderer.cgContext.setFillColor(gray: 0, alpha: 1)
      renderer.cgContext.fill(page)
    }
    let document = try ReceiptDocument(data)
    for pixels in [60, 720] {
      let image = try document.render(page: 0, pixels: pixels)
      #expect(image.width == pixels * 3 / 4)
      #expect(image.height == pixels)
      let bytes = try #require(image.dataProvider?.data)
      let buffer = try #require(CFDataGetBytePtr(bytes))
      // Sample inside the top left corner, away from antialiased edges.
      let offset = 4 * image.bytesPerRow + 4 * image.bitsPerPixel / 8
      #expect(buffer[offset] == 0)
    }
  }

  @Test func linksAreScopedAndNeverTargetWallet() throws {
    let first = ReceiptActivity(connectionID: "first") { [] }
    let second = ReceiptActivity(connectionID: "second") { [] }
    var transaction = try expense()
    let key = try #require(first.link(for: transaction))
    #expect(key != second.link(for: transaction))
    transaction.detail.source = .wallet
    #expect(first.link(for: transaction) == nil)
    transaction.detail.source = nil
    #expect(first.link(for: transaction) == nil)
  }

  @Test func modelGetsBothEndsOfLongReceiptsAndCanPickTheMerchant() async throws {
    let text = "Welcome\nNorth Park\n" + String(repeating: "Item $1.00\n", count: 500) + "GRAND TOTAL: $48.26"
    let result = try await ReceiptReader.recognized(text) { input in
      #expect(input.count <= 3_000)
      #expect(input.hasPrefix("Welcome\nNorth Park"))
      #expect(input.hasSuffix("GRAND TOTAL: $48.26"))
      return ("North Park", "$48.26")
    }
    #expect(result.source == .visionAndModel)
    #expect(ReceiptPrint(evidence: result).merchant == "North Park")
    #expect(ReceiptPrint(evidence: result).total == "$48.26")
    let charge = try expense()
    #expect(result.suggests(charge))
  }

  @Test func visionKeepsTheFinalTotalWhenTheModelFailsOrReturnsUnsupportedFields() async throws {
    let text = "North Park\nSubtotal $48.26\nTax $3.74\nAmount Paid:\n$52.00"
    let unavailable = try await ReceiptReader.recognized(text) { _ in nil }
    let failed = try await ReceiptReader.recognized(text) { _ in throw ReceiptFailure.readFailed }
    let invented = try await ReceiptReader.recognized(text) { _ in ("Other Store", "$48.26") }
    let charge = try expense()
    for result in [unavailable, failed, invented] {
      #expect(result.source == .vision)
      #expect(ReceiptPrint(evidence: result).merchant == "North Park")
      #expect(result.total == "$52.00")
      #expect(result.suggests(charge) == false)
    }
  }

  @Test func readingRejectsEmptyTextAndPropagatesCancellation() async {
    await #expect(throws: ReceiptFailure.readFailed) {
      try await ReceiptReader.recognized(" \n ") { _ in
        Issue.record("An empty receipt reached the model.")
        return nil
      }
    }
    await #expect(throws: CancellationError.self) {
      try await ReceiptReader.recognized("North Park") { _ in throw CancellationError() }
    }
  }

  @Test func suggestionsRequireBothCluesAndPreserveTies() throws {
    let first = try expense()
    var other = first
    other.id = UUID()
    let evidence = ReceiptEvidence(text: "NORTH PARK\nTOTAL $48.26")
    #expect([first, other].filter(evidence.suggests).count == 2)
    #expect(!ReceiptEvidence(text: "North Park EUR 48.26").suggests(first))
    #expect(!ReceiptEvidence(text: "North Park 48.26", total: "8.26").suggests(first))
    #expect(!ReceiptEvidence(text: "North Park $148.26").suggests(first))
    #expect(!ReceiptEvidence(text: "Other Store $48.26").suggests(first))
    #expect(!ReceiptEvidence(text: "North Park 48.26 52.00", total: "52.00").suggests(first))
    #expect(!ReceiptEvidence(text: "North Park", total: "48.26").suggests(first))
    other.detail.isPending = true
    #expect(!evidence.suggests(other))
    other.detail.isPending = false
    other.detail.source = .wallet
    #expect(!evidence.suggests(other))
    other.detail.source = .sure
    other.kind = .income
    #expect(!evidence.suggests(other))
  }

  @Test func suggestionsSortByLocalSavedDayAndKeepTiesAcrossMonths() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let saved = try #require(ISO8601DateFormatter().date(from: "2024-03-01T06:10:00Z"))
    var later = try expense()
    later.date = try LocalDate(year: 2024, month: 3, day: 1)
    var earlier = try expense()
    earlier.date = try LocalDate(year: 2024, month: 2, day: 28)
    var closest = try expense()
    closest.date = try LocalDate(year: 2024, month: 2, day: 29)
    let sorted = ReceiptChargeList.nearest([later, earlier, closest], to: saved, calendar: calendar)
    #expect(sorted == [closest, later, earlier])
    #expect(ReceiptChargeList.nearest([earlier, later], to: saved, calendar: calendar) == [earlier, later])
  }

  @Test func transactionGroupsPreserveProximityAndAccountOrder() throws {
    let closest = try expense()
    var otherDay = try expense()
    otherDay.date = try LocalDate(year: 2026, month: 12, day: 14)
    let sameDay = try expense()
    let groups = ReceiptChargeList.days([closest, otherDay, sameDay])
    #expect(groups.map(\.id) == [closest.date, otherDay.date])
    #expect(groups.first?.charges == [closest, sameDay])
    #expect(groups.last?.charges == [otherDay])
    #expect(ReceiptChargeList.days([]).isEmpty)
  }

  @Test func unmatchedAgeCountsLocalDaysAcrossDaylightSavingTime() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let saved = try #require(ISO8601DateFormatter().date(from: "2024-03-10T08:30:00Z"))
    let nextDay = try #require(ISO8601DateFormatter().date(from: "2024-03-11T07:01:00Z"))
    let receipt = Receipt(id: "ticket", savedAt: saved, pages: 1, isPDF: false)
    let row = ReceiptInbox.Row(receipt, review: ReceiptReview())
    #expect(row.daysSinceCapture(on: saved, calendar: calendar) == 0)
    #expect(row.daysSinceCapture(on: nextDay, calendar: calendar) == 1)
    #expect(row.daysSinceCapture(on: date, calendar: calendar) == 0)
  }

  @Test func chargeSearchCombinesAccountWithMerchantDateAndAmount() async throws {
    var first = try expense()
    first.detail.accountName = "Checking"
    var second = try expense()
    second.detail.statementDescription = "North Park WEST"
    let charges = [first, second]
    let names = [second.accountID: "Travel card"]
    var list = ReceiptChargeList(scope: .suggested)
    for term in ["travel", "WEST"] {
      list.search = term
      #expect(try await list.results(charges, accountNames: names) == [second])
    }
    list.accountID = first.accountID
    #expect(try await list.results(charges, accountNames: names).isEmpty)
    for term in ["  ", "checking", "north", "48.26", "2026-12-15", FinanceFormatters.fullDate(first.date)] {
      list.search = term
      #expect(try await list.results(charges, accountNames: names) == [first])
    }
  }

  @Test func respectsCurrencyPrecision() throws {
    let yen = try expense(code: "JPY")
    let dinars = try expense(code: "KWD")
    #expect(ReceiptEvidence(text: "North Park 4826").suggests(yen))
    #expect(ReceiptEvidence(text: "North Park 4,826").suggests(dinars))
    #expect(!ReceiptEvidence(text: "North Park 48.26").suggests(yen))
  }

  @Test func waitingReceiptCanMatchAfterNewExpensesArrive() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReceiptStore(storage: ReceiptFiles(directory: directory), reader: SampleReader(), now: { date })
    try await store.save(photo)
    let receipt = try #require(store.inbox.first)
    let review = ReceiptReview()
    let expense = try expense()
    await review.load(store.inbox, store: store, activity: ReceiptActivity(connectionID: "first") { [] })
    #expect(review.matches[receipt.id]?.isEmpty == true)
    await review.load(store.inbox, store: store, activity: ReceiptActivity(connectionID: "first") { [expense] })
    #expect(review.matches[receipt.id] == [expense])
    #expect(store.inbox == [receipt])
    await review.load(store.inbox, store: store, activity: ReceiptActivity(connectionID: "other") { [] })
    #expect(review.matches[receipt.id]?.isEmpty == true)
  }

  @Test func inboxScopesUseSavedDatesAndKeepIndependentOrders() async throws {
    let review = ReceiptReview()
    let items = (0..<1_284).map { index in
      Receipt(id: String(index), savedAt: date.addingTimeInterval(-Double(index) * 86_400),
              pages: 1, isPDF: false, filing: index < 3 ? .inbox : .filed)
    }
    let rows = items.map { ReceiptInbox.Row($0, review: review) }
    var inbox = ReceiptInbox()
    #expect(inbox.results(rows).items.count == 1_284)
    #expect(inbox.results(rows).items.first?.id == "0")
    inbox.filter = .filed
    #expect(inbox.results(rows).items.first?.id == "3")
    inbox.filter = .unmatched
    #expect(inbox.results(rows).items.map(\.id) == ["2", "1", "0"])
    inbox.order = .newest
    inbox.filter = .review
    #expect(inbox.order == .oldest)
    inbox.filter = .unmatched
    #expect(inbox.order == .newest)
    inbox.period = DateInterval(start: items[2].savedAt, end: date)
    #expect(inbox.results(rows).items.map(\.id) == ["1", "2"])
  }

  @Test func printedDetailsSupportSearchAndSortWithoutAServer() {
    let review = ReceiptReview()
    let rows = ["", "North Park\nTOTAL $48.26", "Ace\nTOTAL $9.25", "Woods\nTOTAL $100.00"]
      .enumerated().map { index, text in
        var receipt = Receipt(id: String(index), savedAt: date, pages: 1, isPDF: true, filing: .filed)
        receipt.printed = ReceiptPrint(evidence: ReceiptEvidence(text: text))
        return ReceiptInbox.Row(receipt, review: review)
      }
    var inbox = ReceiptInbox()
    inbox.order = .lowest
    #expect(inbox.results(rows).items.map(\.id) == ["2", "1", "3", "0"])
    inbox.order = .highest
    #expect(inbox.results(rows).items.map(\.id) == ["3", "1", "2", "0"])
    inbox.order = .merchant
    #expect(inbox.results(rows).items.map(\.id) == ["2", "1", "3", "0"])
    inbox.search = "park"
    #expect(inbox.results(rows).items.map(\.id) == ["1"])
    inbox.search = "9.25"
    #expect(inbox.results(rows).items.map(\.id) == ["2"])
    inbox.search = date.formatted(date: .abbreviated, time: .omitted)
    #expect(inbox.results(rows).items.count == 4)
    #expect(ReceiptPrint(evidence: ReceiptEvidence(text: "Subtotal 29.45", total: "29.45")).total == nil)
    #expect(ReceiptPrint(evidence: ReceiptEvidence(text: "TOTAL 1.00\nTOTAL 2.00")).total == nil)
  }

  @Test func reviewCountAndDismissalFollowTheCurrentConnection() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let disk = ReceiptFiles(directory: directory)
    let store = ReceiptStore(storage: disk, reader: SampleReader(), now: { date })
    try await store.save(photo)
    let first = try expense()
    var second = first
    second.id = UUID()
    let activity = ReceiptActivity(connectionID: "first") { [first, second] }
    await store.review.load(store.receipts, store: store, activity: activity)
    let receipt = try #require(store.inbox.first)
    #expect(store.reviewCount == 1)
    #expect(ReceiptInbox.Row(receipt, review: store.review).matchCount == 2)
    #expect(store.review.currentLink(for: first, activity: activity) == activity.link(for: first))
    var changed = first
    changed.merchant = "Different shop"
    #expect(store.review.currentLink(for: changed, activity: activity) == nil)
    #expect(store.review.currentLink(for: first, activity: ReceiptActivity(connectionID: "other") { [first] }) == nil)
    try await store.dismissSuggestions(receipt, activity: activity)
    #expect(store.reviewCount == 0)
    let reopened = ReceiptStore(storage: disk, reader: SampleReader(), now: { date })
    await reopened.load()
    await reopened.review.load(reopened.receipts, store: reopened, activity: activity)
    #expect(reopened.reviewCount == 0)
    let other = ReceiptActivity(connectionID: "other") { [first] }
    await reopened.review.load(reopened.receipts, store: reopened, activity: other)
    #expect(reopened.reviewCount == 1)
    let link = try #require(other.link(for: first))
    try await reopened.file(receipt, as: link)
    #expect(reopened.reviewCount == 0)
    let filed = try #require(reopened.filed.first)
    #expect(ReceiptInbox.Row(filed, review: reopened.review).transaction == first)
    await reopened.review.load(reopened.receipts, store: reopened, activity: nil)
    #expect(reopened.review.expenses.isEmpty)
    #expect(ReceiptInbox.Row(filed, review: reopened.review).transaction == nil)
  }

  @Test func failedWriteDoesNotFileTheReceipt() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = ReceiptFiles(directory: directory)
    let store = ReceiptStore(storage: storage, reader: SampleReader(), now: { date })
    try await store.save(photo)
    let receipt = try #require(store.inbox.first)
    try await storage.delete(receipt)
    await #expect(throws: (any Error).self) { try await store.file(receipt, as: .filed) }
    #expect(store.inbox == [receipt])
  }

  private func expense(code: String = "USD") throws -> FinanceTransaction {
    FinanceTransaction(
      id: UUID(), merchant: "North Park", category: "Groceries", symbol: "cart",
      date: try LocalDate(year: 2026, month: 12, day: 15),
      amount: Money(minorUnits: 4826, currency: try #require(CurrencyCode(code))),
      kind: .expense, accountID: UUID(), detail: TransactionDetail(source: .sure)
    )
  }
}

private struct SampleReader: ReceiptReading {
  func read(_ url: URL) async throws -> Data { throw ReceiptFailure.readFailed }
  func preview(_ data: Data, page: Int, pixels: Int) async throws -> CGImage { throw ReceiptFailure.readFailed }
  func evidence(_ data: Data) async throws -> ReceiptEvidence { ReceiptEvidence(text: "North Park USD 48.26") }
}
