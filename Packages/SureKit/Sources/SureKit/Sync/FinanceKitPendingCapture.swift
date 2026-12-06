import Foundation

public struct FinanceKitPendingCapture: Codable, Equatable, Sendable {
  public var id: UUID
  public var nextCheckpoint: Data
  public var batches: [FinanceKitPendingBatch]
  public var nextBatchIndex: Int

  public var currentBatch: FinanceKitPendingBatch? {
    batches.indices.contains(nextBatchIndex) ? batches[nextBatchIndex] : nil
  }

  public init(id: UUID, nextCheckpoint: Data, batches: [FinanceKitPendingBatch], nextBatchIndex: Int) {
    self.id = id
    self.nextCheckpoint = nextCheckpoint
    self.batches = batches
    self.nextBatchIndex = nextBatchIndex
  }
}
