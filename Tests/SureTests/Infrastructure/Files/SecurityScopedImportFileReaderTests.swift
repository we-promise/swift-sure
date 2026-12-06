import Foundation
import Testing
@testable import Sure

@Suite("Import file reader")
struct SecurityScopedImportFileReaderTests {
  @Test("UTF-8 is read as it is, without a byte-order mark")
  func utf8() throws {
    #expect(try SecurityScopedImportFileReader.text(from: Data("Date,Amount\n".utf8)) == "Date,Amount\n")
    #expect(try SecurityScopedImportFileReader.text(from: Data([0xEF, 0xBB, 0xBF] + Array("a,b\n".utf8))) == "a,b\n")
  }

  @Test("A Windows-1252 bank export is still read as text")
  func windows1252() throws {
    // "Café" with é as the single byte 0xE9, which is not valid UTF-8.
    let data = Data([0x43, 0x61, 0x66, 0xE9, 0x0A])
    #expect(try SecurityScopedImportFileReader.text(from: data) == "Café\n")
  }

  @Test("Binary, empty and blank files are refused")
  func refused() {
    #expect(throws: ImportFileFailure.notText) {
      try SecurityScopedImportFileReader.text(from: Data([0x25, 0x50, 0x44, 0x46, 0x00, 0xFF, 0xD8]))
    }
    #expect(throws: ImportFileFailure.notText) {
      try SecurityScopedImportFileReader.text(from: Data([0x61, 0x00, 0x62]))
    }
    #expect(throws: ImportFileFailure.empty) { try SecurityScopedImportFileReader.text(from: Data()) }
    #expect(throws: ImportFileFailure.empty) { try SecurityScopedImportFileReader.text(from: Data(" \n\n".utf8)) }
  }

  @Test("A file is read from disk under its own name, and its kind follows the name")
  func read() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("sure-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("All Data.NDJSON")
    try Data("{}\n".utf8).write(to: url)

    let file = try await SecurityScopedImportFileReader().read(url)
    #expect(file == ImportFile(name: "All Data.NDJSON", content: "{}\n"))
    #expect(file.kind == .sure)
    #expect(ImportFile(name: "bank.csv", content: "").kind == .transactions)

    await #expect(throws: ImportFileFailure.unreadable) {
      _ = try await SecurityScopedImportFileReader().read(folder.appendingPathComponent("missing.csv"))
    }
    await #expect(throws: ImportFileFailure.tooLarge) {
      _ = try await SecurityScopedImportFileReader(maximumBytes: 2).read(url)
    }
  }
}
