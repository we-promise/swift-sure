import Foundation

public struct FinanceKitBatchPayload: Codable, Equatable, Sendable {
  public var protocolVersion: Int
  public var connectionID: UUID
  public var publisherID: UUID
  public var generation: UInt64
  public var streamID: UUID
  public var batchID: UUID
  public var sequence: UInt64
  public var predecessorDigest: String?
  public var captureID: UUID
  public var chunkIndex: Int
  public var chunkCount: Int
  public var captureMode: FinanceKitCaptureMode
  public var snapshotComplete: Bool
  public var capturedAt: Date
  public var selectedSourceAccountIDs: [UUID]
  public var events: [FinanceKitSourceEvent]

  private enum CodingKeys: String, CodingKey {
    case protocolVersion = "protocol_version"
    case connectionID = "connection_id"
    case publisherID = "publisher_id"
    case generation
    case streamID = "stream_id"
    case batchID = "batch_id"
    case sequence
    case predecessorDigest = "predecessor_digest"
    case captureID = "capture_id"
    case chunkIndex = "chunk_index"
    case chunkCount = "chunk_count"
    case captureMode = "capture_mode"
    case snapshotComplete = "snapshot_complete"
    case capturedAt = "captured_at"
    case selectedSourceAccountIDs = "selected_source_account_ids"
    case events
  }

  public init(
    protocolVersion: Int,
    connectionID: UUID,
    publisherID: UUID,
    generation: UInt64,
    streamID: UUID,
    batchID: UUID,
    sequence: UInt64,
    predecessorDigest: String? = nil,
    captureID: UUID,
    chunkIndex: Int,
    chunkCount: Int,
    captureMode: FinanceKitCaptureMode,
    snapshotComplete: Bool,
    capturedAt: Date,
    selectedSourceAccountIDs: [UUID],
    events: [FinanceKitSourceEvent]
  ) {
    self.protocolVersion = protocolVersion
    self.connectionID = connectionID
    self.publisherID = publisherID
    self.generation = generation
    self.streamID = streamID
    self.batchID = batchID
    self.sequence = sequence
    self.predecessorDigest = predecessorDigest
    self.captureID = captureID
    self.chunkIndex = chunkIndex
    self.chunkCount = chunkCount
    self.captureMode = captureMode
    self.snapshotComplete = snapshotComplete
    self.capturedAt = capturedAt
    self.selectedSourceAccountIDs = selectedSourceAccountIDs
    self.events = events
  }
}
