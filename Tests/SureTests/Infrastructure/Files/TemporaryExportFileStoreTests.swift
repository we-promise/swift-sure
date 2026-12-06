import Foundation
import Testing
@testable import Sure

@Suite("Temporary export file store")
struct TemporaryExportFileStoreTests {
  private func makeDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("sure-tests-\(UUID().uuidString)", isDirectory: true)
  }

  @Test("A file is saved under Sure's name in a folder of its own, and removed with it")
  func saveAndRemove() async throws {
    let directory = makeDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = TemporaryExportFileStore(directory: directory)

    let first = try await store.save(Data([1, 2]), named: "sure_export.zip")
    let second = try await store.save(Data([3]), named: "sure_export.zip")
    #expect(first.lastPathComponent == "sure_export.zip")
    #expect(first != second)
    #expect(try Data(contentsOf: first) == Data([1, 2]))

    await store.remove(first)
    #expect(!FileManager.default.fileExists(atPath: first.path))
    #expect(FileManager.default.fileExists(atPath: second.path))

    await store.removeAll()
    #expect(!FileManager.default.fileExists(atPath: directory.path))
  }

  @Test("Only files inside the store's own folder are ever removed")
  func removeOutside() async throws {
    let directory = makeDirectory()
    let outside = makeDirectory()
    try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
    defer {
      try? FileManager.default.removeItem(at: directory)
      try? FileManager.default.removeItem(at: outside)
    }
    let other = outside.appendingPathComponent("keep.zip")
    try Data([1]).write(to: other)

    await TemporaryExportFileStore(directory: directory).remove(other)
    #expect(FileManager.default.fileExists(atPath: other.path))
  }

  @Test("A file name from the server cannot leave the folder")
  func safeName() {
    #expect(TemporaryExportFileStore.safeName("../../etc/passwd") == "passwd")
    #expect(TemporaryExportFileStore.safeName("a/b/export.zip") == "export.zip")
    #expect(TemporaryExportFileStore.safeName("  ") == "sure-export.zip")
    #expect(TemporaryExportFileStore.safeName("..") == "sure-export.zip")
    #expect(TemporaryExportFileStore.safeName("") == "sure-export.zip")
  }
}
