import Foundation

public protocol FinanceKitPublisherLifecycleHandling: Sendable {
  func install(configuration: FinanceKitPublisherConfiguration, credential: String,
               approval: FinanceKitSharingApproval) async throws
  func sharingApproval() async -> FinanceKitSharingApproval?
  func renewCredential() async throws
  func repair() async throws
  func blockBackgroundDelivery() throws
  /// The connection this device publishes to, read back from durable publisher
  /// state so a relaunched app can reach the control plane without re-enrolling.
  func configuredConnectionID() async -> UUID?
  func requiresRepair() async -> Bool
  func batchRejection() async -> FinanceKitBatchRejection?
  func batchValidationIssue() async -> FinanceKitEventValidationIssue?
  func resumeIfConfigured() async
  func suspend() async
  func hasPendingConsentWithdrawal() async -> Bool
  func stopKeepingHistory() async throws
  func setPendingDisconnection(_ target: FinanceKitDisconnectTarget, pending: Bool) async throws
  func disconnect() async throws
}

extension FinanceKitPublisherLifecycleHandling {
  public func sharingApproval() async -> FinanceKitSharingApproval? { nil }
  public func setPendingDisconnection(_ target: FinanceKitDisconnectTarget, pending: Bool) async throws {
    throw FinanceKitSyncError.invalidState
  }
  public func hasPendingConsentWithdrawal() async -> Bool { false }
  public func stopKeepingHistory() async throws { try await disconnect() }
  public func requiresRepair() async -> Bool { false }
  public func batchRejection() async -> FinanceKitBatchRejection? { nil }
  public func batchValidationIssue() async -> FinanceKitEventValidationIssue? { nil }
}
