import Foundation

/// What a Sure server offers for full data exports.
protocol ExportsClient {
  /// Every export, across every page.
  func fetchExports() async throws -> [DataExport]
  func fetchExport(id: UUID) async throws -> DataExport
  /// Asks Sure to prepare a new export.
  func requestExport() async throws -> DataExport
  /// The finished file's bytes.
  func downloadExport(id: UUID) async throws -> Data
}
