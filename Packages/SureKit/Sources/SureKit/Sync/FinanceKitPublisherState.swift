import Foundation

public struct FinanceKitPublisherState: Codable, Equatable, Sendable {
  public static let currentSchemaVersion = 1

  public var schemaVersion: Int
  public var configuration: FinanceKitPublisherConfiguration?
  /// Absent on older installations. Never infer a review from a server grant.
  public var sharingApproval: FinanceKitSharingApproval?
  public var checkpoint: Data?
  public var nextSequence: UInt64
  public var predecessorDigest: String?
  public var pendingCapture: FinanceKitPendingCapture?
  public var requiresRepair: Bool
  public var lastAcceptedAt: Date?
  public var consentWithdrawalPending: Bool? = nil
  public var pendingDisconnections: [FinanceKitDisconnectTarget]? = nil
  public var batchRejection: FinanceKitBatchRejection? = nil

  var approvedConfiguration: FinanceKitPublisherConfiguration? {
    guard consentWithdrawalPending != true, let configuration,
          sharingApproval?.matches(configuration) == true else { return nil }
    return configuration
  }

  public static var empty: FinanceKitPublisherState {
    FinanceKitPublisherState(
      schemaVersion: currentSchemaVersion,
      configuration: nil,
      checkpoint: nil,
      nextSequence: 1,
      predecessorDigest: nil,
      pendingCapture: nil,
      requiresRepair: false,
      lastAcceptedAt: nil
    )
  }

  public init(
    schemaVersion: Int,
    configuration: FinanceKitPublisherConfiguration? = nil,
    checkpoint: Data? = nil,
    nextSequence: UInt64,
    predecessorDigest: String? = nil,
    pendingCapture: FinanceKitPendingCapture? = nil,
    requiresRepair: Bool,
    lastAcceptedAt: Date? = nil,
    consentWithdrawalPending: Bool? = nil,
    pendingDisconnections: [FinanceKitDisconnectTarget]? = nil,
    batchRejection: FinanceKitBatchRejection? = nil
  ) {
    self.schemaVersion = schemaVersion
    self.configuration = configuration
    self.checkpoint = checkpoint
    self.nextSequence = nextSequence
    self.predecessorDigest = predecessorDigest
    self.pendingCapture = pendingCapture
    self.requiresRepair = requiresRepair
    self.lastAcceptedAt = lastAcceptedAt
    self.consentWithdrawalPending = consentWithdrawalPending
    self.pendingDisconnections = pendingDisconnections
    self.batchRejection = batchRejection
  }
}
