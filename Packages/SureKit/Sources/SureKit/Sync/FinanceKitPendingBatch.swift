import Foundation

public struct FinanceKitPendingBatch: Codable, Equatable, Sendable {
  public var id: UUID
  public var sequence: UInt64
  public var predecessorDigest: String?
  public var payloadDigest: String
  public var body: Data

  public init(
    id: UUID,
    sequence: UInt64,
    predecessorDigest: String? = nil,
    payloadDigest: String,
    body: Data
  ) {
    self.id = id
    self.sequence = sequence
    self.predecessorDigest = predecessorDigest
    self.payloadDigest = payloadDigest
    self.body = body
  }
}
