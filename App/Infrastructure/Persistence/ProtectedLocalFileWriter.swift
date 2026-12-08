import Foundation

struct ProtectedLocalFileWriter {
  var fileManager: FileManager = .default

  func write(_ data: Data, to url: URL) throws {
    let directory = url.deletingLastPathComponent()
    try fileManager.createDirectory(at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try data.write(to: url, options: [.atomic, .completeFileProtection])
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    var protectedURL = url
    try protectedURL.setResourceValues(values)
  }
}
