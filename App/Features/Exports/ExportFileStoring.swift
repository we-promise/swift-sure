import Foundation

/// Where a downloaded export waits to be shared. The file is the person's
/// financial data: it is kept only as long as it is needed.
protocol ExportFileStoring: Sendable {
  func save(_ data: Data, named filename: String) async throws -> URL
  func remove(_ url: URL) async
  /// Removes every export file, including ones left by an earlier run.
  func removeAll() async
}
