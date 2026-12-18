import CoreGraphics
import Foundation

/// A document the person saved on this device. A link belongs to the receipt,
/// never to a server or Wallet record.
struct Receipt: Identifiable, Codable, Equatable, Sendable {
  static let byteLimit = 10 * 1024 * 1024
  static let pageLimit = 10

  enum Filing: Codable, Equatable, Sendable {
    case inbox
    case filed
    case linked(String)
  }

  let id: String
  let savedAt: Date
  let pages: Int
  let isPDF: Bool
  var filing: Filing = .inbox
  // Only fields copied from the original, never data from a connected account.
  var printed: ReceiptPrint?
  var dismissedLinks: Set<String>?
}

protocol ReceiptStorage: Sendable {
  func list() async throws -> [Receipt]
  func save(_ data: Data, at date: Date) async throws -> Receipt
  func original(for receipt: Receipt) async throws -> Data
  func update(_ receipt: Receipt) async throws
  func delete(_ receipt: Receipt) async throws
}

enum ReceiptFailure: Error {
  case invalidDocument, tooLarge, tooManyPages, duplicate, readFailed
}

/// All file access, image decoding and text recognition happen off the UI actor.
protocol ReceiptReading: Sendable {
  func read(_ url: URL) async throws -> Data
  func preview(_ data: Data, page: Int, pixels: Int) async throws -> CGImage
  func evidence(_ data: Data) async throws -> ReceiptEvidence
}
