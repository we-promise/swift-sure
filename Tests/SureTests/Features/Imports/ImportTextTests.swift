import Foundation
import Testing
@testable import Sure

@Suite("Import and export wording")
struct ImportTextTests {
  @Test("Sure's type names become plain words; an unknown one keeps Sure's name")
  func kind() {
    #expect(ImportText.kind("TransactionImport") == "Transactions")
    #expect(ImportText.kind("SureImport") == "Sure export")
    #expect(ImportText.kind("FutureImport") == "FutureImport")
  }

  @Test("A pending import says whether Sure has the file")
  func status() {
    var record = ImportFixture.record(1, status: .pending)
    #expect(ImportText.status(record) == "Uploaded, not imported yet")
    record.isUploaded = false
    #expect(ImportText.status(record) == "Waiting for a file")
    #expect(ImportText.status(ImportFixture.record(1, status: .revertFailed)) == "Couldn’t be undone")
  }

  @Test("What Sure said about a file leads with the count and names missing columns")
  func checkLines() {
    var check = ImportFixture.check(rows: 1)
    #expect(ImportText.checkLines(check, kind: .transactions) == ["Sure read 1 row."])
    check.missingRequiredHeaders = ["Date", "Amount"]
    #expect(ImportText.checkLines(check, kind: .transactions).last == "Missing columns: Date, Amount.")
    check.missingRequiredHeaders = []
    check.rowsCount = 5
    check.invalidRowsCount = 2
    #expect(ImportText.checkLines(check, kind: .sure) == ["Sure read 5 records.", "2 of them can’t be used."])
  }

  @Test("A date pattern is shown as a date")
  func dateExample() {
    #expect(ImportText.dateExample("%d.%m.%Y") == "31.12.2026")
    #expect(ImportText.dateExample("%m/%d/%y") == "12/31/26")
  }

  @Test("A finished Sure export lists Sure's counts in a steady order")
  func summary() {
    let lines = ImportText.summaryLines(["transactions": ["created": 4, "skipped_rows": 1], "accounts": ["created": 2], "tags": [:]])
    #expect(lines == ["Accounts: 2 created", "Transactions: 4 created, 1 skipped rows"])
  }

  @Test("An export's state says when the file is ready and how large it is")
  func exportStatus() {
    let date = Date(timeIntervalSince1970: 1_790_000_000)
    var export = DataExport(id: ImportFixture.id(1), status: .processing, filename: "a.zip", isDownloadable: false,
      byteSize: nil, createdAt: date, updatedAt: date)
    #expect(ExportText.status(export) == "Being prepared")
    export.status = .completed
    #expect(ExportText.status(export) == "Finished, but the file is no longer kept")
    export.isDownloadable = true
    #expect(ExportText.status(export) == "Ready")
    export.byteSize = 2_048
    #expect(ExportText.status(export).hasPrefix("Ready · "))
  }

  @Test("Failures are worded for what was being done, and a cancellation is not an error")
  func failures() {
    #expect(DataTransferFailure(SureAPIError.unexpectedStatus(409), during: .downloading).message == "This export isn’t ready yet.")
    #expect(DataTransferFailure(SureAPIError.forbidden, during: .importing).message.contains("can only read"))
    #expect(DataTransferFailure(SureAPIError.forbidden, during: .reading).message.contains("isn’t allowed"))
    #expect(DataTransferFailure(SureAPIError.server(500), during: .importing).message.contains("Sure on the web"))
    #expect(DataTransferFailure(SureAPIError.server(500), during: .reading).message == DataFailure.server.localizedDescription)
    #expect(DataTransferFailure(ImportFileFailure.notText, during: .reading).message.contains("text file"))
    #expect(DataTransferFailure(ImportChunker.Failure.lineTooLong, during: .importing).message.contains("too large"))
    #expect(DataTransferFailure(CancellationError(), during: .importing).isCancellation)
    #expect(!DataTransferFailure(SureAPIError.transport, during: .importing).isCancellation)
  }
}
