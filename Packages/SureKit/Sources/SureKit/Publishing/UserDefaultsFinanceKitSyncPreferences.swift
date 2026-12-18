import Foundation

@MainActor
public final class UserDefaultsFinanceKitSyncPreferences: FinanceKitSyncPreferences {
  private var defaults: UserDefaults

  private let connectionID: @MainActor () -> String?
  private let ownerKey = "financeKitSyncConsentConnectionID"

  public init(defaults: UserDefaults, connectionID: @escaping @MainActor () -> String?) {
    self.defaults = defaults
    self.connectionID = connectionID
  }

  public var consentWithdrawalPending: Bool {
    get { defaults.bool(forKey: "financeKitSyncConsentWithdrawalPending") }
    set { defaults.set(newValue, forKey: "financeKitSyncConsentWithdrawalPending") }
  }

  public var hasUnmatchedConsent: Bool {
    let hasGrant = defaults.string(forKey: ownerKey) != nil || defaults.bool(forKey: "financeKitSyncConsentAcknowledged")
    return hasGrant && consentAcknowledged != true
  }

  public var consentAcknowledged: Bool? {
    // A legacy flag or a configured publisher cannot prove which session consented.
    // Return false, not nil, so refresh cannot infer consent from either one.
    get {
      guard let id = connectionID(), !id.isEmpty else { return false }
      return defaults.string(forKey: ownerKey) == id
    }
    set {
      defaults.removeObject(forKey: "financeKitSyncConsentAcknowledged")
      defaults.set(newValue == true ? connectionID() : nil, forKey: ownerKey)
    }
  }
}
