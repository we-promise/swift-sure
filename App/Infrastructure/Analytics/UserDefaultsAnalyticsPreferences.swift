import Foundation

@MainActor
struct UserDefaultsAnalyticsPreferences: AnalyticsPreferences {
  nonisolated static let storageKey = "sureUsageAnalyticsEnabled"
  var defaults: UserDefaults

  var analyticsEnabled: Bool {
    get { (defaults.object(forKey: Self.storageKey) as? Bool) ?? true }
    set { defaults.set(newValue, forKey: Self.storageKey) }
  }
}
