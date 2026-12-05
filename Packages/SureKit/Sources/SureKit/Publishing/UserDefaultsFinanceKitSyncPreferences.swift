import Foundation

@MainActor
public final class UserDefaultsFinanceKitSyncPreferences: FinanceKitSyncPreferences {
  private var defaults: UserDefaults

  public init(defaults: UserDefaults) { self.defaults = defaults }

  public var consentWithdrawalPending: Bool {
    get { defaults.bool(forKey: "financeKitSyncConsentWithdrawalPending") }
    set { defaults.set(newValue, forKey: "financeKitSyncConsentWithdrawalPending") }
  }

  public var consentAcknowledged: Bool? {
    get { defaults.object(forKey: "financeKitSyncConsentAcknowledged") as? Bool }
    set {
      if let newValue { defaults.set(newValue, forKey: "financeKitSyncConsentAcknowledged") }
      else { defaults.removeObject(forKey: "financeKitSyncConsentAcknowledged") }
    }
  }
}
