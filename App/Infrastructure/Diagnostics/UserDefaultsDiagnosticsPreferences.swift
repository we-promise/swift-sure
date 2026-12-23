import Foundation

@MainActor
struct UserDefaultsDiagnosticsPreferences: DiagnosticsPreferences {
  nonisolated static let storageKey = "sureDiagnosticsEnabled"
  var defaults: UserDefaults

  var diagnosticsEnabled: Bool {
    get { (defaults.object(forKey: Self.storageKey) as? Bool) ?? true }
    set { defaults.set(newValue, forKey: Self.storageKey) }
  }
}
