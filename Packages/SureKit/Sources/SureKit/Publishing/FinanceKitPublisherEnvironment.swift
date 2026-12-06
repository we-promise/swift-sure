import Foundation

public struct FinanceKitPublisherEnvironment: Sendable {
  public static let applicationGroupIdentifier = "group.am.sure.insights.financekit"
  public static let keychainGroupInfoKey = "SureFinanceKitKeychainAccessGroup"

  public var stateURL: URL
  public var lockURL: URL
  public var revocationURL: URL
  public var keychainAccessGroup: String

  public static func live(
    bundle: Bundle = .main,
    fileManager: FileManager = .default
  ) throws -> FinanceKitPublisherEnvironment {
    guard let container = fileManager.containerURL(
      forSecurityApplicationGroupIdentifier: applicationGroupIdentifier
    ),
    let keychainAccessGroup = bundle.object(
      forInfoDictionaryKey: keychainGroupInfoKey
    ) as? String,
    !keychainAccessGroup.isEmpty,
    !keychainAccessGroup.contains("$(") else {
      throw FinanceKitPublisherEnvironmentError.unavailable
    }
    let directory = container.appendingPathComponent("Publisher", isDirectory: true)
    return FinanceKitPublisherEnvironment(
      stateURL: directory.appendingPathComponent("state.json"),
      lockURL: directory.appendingPathComponent("publisher.lock"),
      revocationURL: directory.appendingPathComponent("revoked"),
      keychainAccessGroup: keychainAccessGroup
    )
  }

  public init(stateURL: URL, lockURL: URL, revocationURL: URL, keychainAccessGroup: String) {
    self.stateURL = stateURL
    self.lockURL = lockURL
    self.revocationURL = revocationURL
    self.keychainAccessGroup = keychainAccessGroup
  }
}

public enum FinanceKitPublisherEnvironmentError: Error {
  case unavailable
}
