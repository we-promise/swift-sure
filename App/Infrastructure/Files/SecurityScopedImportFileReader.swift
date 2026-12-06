import Foundation

/// Reads a file from the system file picker. The picker hands out a
/// security-scoped address, so access is opened for the read and closed
/// straight after.
struct SecurityScopedImportFileReader: ImportFileReading {
  /// A guard on memory, not a server limit: Sure exports are sent in parts.
  var maximumBytes = 200 * 1024 * 1024

  func read(_ url: URL) async throws -> ImportFile {
    let maximumBytes = maximumBytes
    return try await Task.detached(priority: .userInitiated) {
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }

      if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maximumBytes {
        throw ImportFileFailure.tooLarge
      }
      let data: Data
      do {
        data = try Data(contentsOf: url, options: .mappedIfSafe)
      } catch {
        throw ImportFileFailure.unreadable
      }
      guard data.count <= maximumBytes else { throw ImportFileFailure.tooLarge }
      return ImportFile(name: url.lastPathComponent, content: try Self.text(from: data))
    }.value
  }

  /// UTF-8 first. Bank exports are often Windows-1252 instead; that is tried
  /// only for data with no NUL byte, so a binary file is not read as text.
  static func text(from data: Data) throws -> String {
    guard !data.isEmpty else { throw ImportFileFailure.empty }
    var text: String
    if let utf8 = String(data: data, encoding: .utf8) {
      text = utf8
    } else if !data.contains(0), let latin = String(data: data, encoding: .windowsCP1252) {
      text = latin
    } else {
      throw ImportFileFailure.notText
    }
    if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
    guard !text.contains("\u{0}") else { throw ImportFileFailure.notText }
    guard !text.allSatisfy(\.isWhitespace) else { throw ImportFileFailure.empty }
    return text
  }
}
