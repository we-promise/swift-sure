import Foundation

/// The minimum durable information needed to retry revocation on the original server.
public struct FinanceKitDisconnectTarget: Codable, Equatable, Sendable {
  public var connectionID: UUID
  public var serverURL: URL

  public init(connectionID: UUID, serverURL: URL) {
    self.connectionID = connectionID
    self.serverURL = serverURL
  }
}
