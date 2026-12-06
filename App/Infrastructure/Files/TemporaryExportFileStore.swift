import Foundation

/// Keeps a downloaded export in the temporary directory until it has been
/// shared. Nothing about the file is logged.
actor TemporaryExportFileStore: ExportFileStoring {
  private let directory: URL
  private let makeID: @Sendable () -> UUID

  init(
    directory: URL = FileManager.default.temporaryDirectory.appendingPathComponent("am.sure.exports", isDirectory: true),
    makeID: @escaping @Sendable () -> UUID = { UUID() }
  ) {
    self.directory = directory
    self.makeID = makeID
  }

  func save(_ data: Data, named filename: String) async throws -> URL {
    // Each download gets its own folder, so the file keeps Sure's name for it.
    let folder = directory.appendingPathComponent(makeID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(Self.safeName(filename), isDirectory: false)
    try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
    return url
  }

  func remove(_ url: URL) async {
    // Only ever delete inside our own folder.
    let folder = url.deletingLastPathComponent()
    guard folder.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path else { return }
    try? FileManager.default.removeItem(at: folder)
  }

  func removeAll() async {
    try? FileManager.default.removeItem(at: directory)
  }

  /// The server names the file; only its last path component is trusted.
  static func safeName(_ filename: String) -> String {
    let name = (filename as NSString).lastPathComponent
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name != ".", name != "..", name != "/" else { return "sure-export.zip" }
    return name
  }
}
