import Foundation

public struct FinanceKitBatchReceipt: Codable, Equatable, Sendable {
  public enum Status: String, Codable, Sendable {
    case accepted
    case processing
    case applied
    case failed
  }

  public var connectionID: UUID
  public var publisherID: UUID
  public var generation: UInt64
  public var streamID: UUID
  public var batchID: UUID
  public var sequence: UInt64
  public var payloadDigest: String
  public var status: Status
  public var acceptedAt: Date
  /// Set once the server has imported the batch; nil while it is only accepted.
  public var appliedAt: Date?
  /// The server's reason when `status` is `failed`.
  public var errorCode: String?

  private enum CodingKeys: String, CodingKey {
    case connectionID = "connection_id"
    case publisherID = "publisher_id"
    case generation
    case streamID = "stream_id"
    case batchID = "batch_id"
    case sequence
    case payloadDigest = "payload_digest"
    case status
    case acceptedAt = "accepted_at"
    case appliedAt = "applied_at"
    case errorCode = "error_code"
  }

  public init(
    connectionID: UUID,
    publisherID: UUID,
    generation: UInt64,
    streamID: UUID,
    batchID: UUID,
    sequence: UInt64,
    payloadDigest: String,
    status: Status,
    acceptedAt: Date,
    appliedAt: Date? = nil,
    errorCode: String? = nil
  ) {
    self.connectionID = connectionID
    self.publisherID = publisherID
    self.generation = generation
    self.streamID = streamID
    self.batchID = batchID
    self.sequence = sequence
    self.payloadDigest = payloadDigest
    self.status = status
    self.acceptedAt = acceptedAt
    self.appliedAt = appliedAt
    self.errorCode = errorCode
  }
}
