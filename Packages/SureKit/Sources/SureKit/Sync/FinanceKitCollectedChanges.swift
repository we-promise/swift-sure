import Foundation

public struct FinanceKitCollectedChanges: Equatable, Sendable {
  public var mode: FinanceKitCaptureMode
  public var capturedAt: Date
  public var events: [FinanceKitSourceEvent]
  public var nextCheckpoint: Data

  public init(
    mode: FinanceKitCaptureMode,
    capturedAt: Date,
    events: [FinanceKitSourceEvent],
    nextCheckpoint: Data
  ) {
    self.mode = mode
    self.capturedAt = capturedAt
    self.events = events
    self.nextCheckpoint = nextCheckpoint
  }
}
