import Foundation

/// The local decision made on the sharing screen. Keep it separate from
/// consent echoed by Sure so a server response cannot expand the selection.
public struct FinanceKitSharingApproval: Codable, Equatable, Sendable {
  public let serverURL: URL
  public let consent: FinanceKitUploadConsent
  // Old reviews did not say the demo is shared with other visitors.
  private let publicDemoAcknowledged: Bool?

  public init(serverURL: URL, accountIDs: [UUID], grantedAt: Date, publicDemoAcknowledged: Bool = false) throws {
    self.serverURL = try FinanceKitPublisherConfiguration.validatedServerURL(serverURL)
    let demo = SureDemoServer.allowsRequest(to: self.serverURL)
    guard !demo || publicDemoAcknowledged else { throw FinanceKitPublisherConfigurationError.invalidConsent }
    self.publicDemoAcknowledged = demo ? true : nil
    consent = try FinanceKitUploadConsent(grantedAt: grantedAt, selectedSourceAccountIDs: accountIDs,
      uploadAuthorized: true, familyVisibilityAcknowledged: true, remoteProcessingAcknowledged: true)
  }

  public func matches(_ configuration: FinanceKitPublisherConfiguration) -> Bool {
    isForServer(configuration.serverURL) &&
      configuration.consent.selectedSourceAccountIDs == consent.selectedSourceAccountIDs &&
      configuration.accountBindings.map(\.sourceAccountID) == consent.selectedSourceAccountIDs
  }

  public func isForServer(_ url: URL?) -> Bool {
    guard let url, !SureDemoServer.allowsRequest(to: url) || publicDemoAcknowledged == true else { return false }
    return (try? FinanceKitPublisherConfiguration.validatedServerURL(url)) == serverURL
  }
}
