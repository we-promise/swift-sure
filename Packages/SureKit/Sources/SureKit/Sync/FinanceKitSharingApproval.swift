import Foundation

/// The local decision made on the sharing screen. Keep it separate from
/// consent echoed by Sure so a server response cannot expand the selection.
public struct FinanceKitSharingApproval: Codable, Equatable, Sendable {
  public let serverURL: URL
  public let consent: FinanceKitUploadConsent

  public init(serverURL: URL, accountIDs: [UUID], grantedAt: Date) throws {
    self.serverURL = try FinanceKitPublisherConfiguration.validatedServerURL(serverURL)
    consent = try FinanceKitUploadConsent(grantedAt: grantedAt, selectedSourceAccountIDs: accountIDs,
      uploadAuthorized: true, familyVisibilityAcknowledged: true, remoteProcessingAcknowledged: true)
  }

  public func matches(_ configuration: FinanceKitPublisherConfiguration) -> Bool {
    configuration.serverURL == serverURL &&
      configuration.consent.selectedSourceAccountIDs == consent.selectedSourceAccountIDs &&
      configuration.accountBindings.map(\.sourceAccountID) == consent.selectedSourceAccountIDs
  }

  public func isForServer(_ url: URL?) -> Bool {
    guard let url else { return false }
    return (try? FinanceKitPublisherConfiguration.validatedServerURL(url)) == serverURL
  }
}
