import Foundation

/// Reads a file the person picked, away from the main actor.
protocol ImportFileReading: Sendable {
  func read(_ url: URL) async throws -> ImportFile
}
