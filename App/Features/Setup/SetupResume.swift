import Foundation

/// Remembers that setup is under way, so an app that iOS closes part-way
/// (it does when Wallet access is changed in Settings) opens back in setup
/// instead of in the app.
enum SetupResume {
  static let storageKey = "sureSetupInProgress"

  static func path(in defaults: UserDefaults = .standard) -> SetupStore.Path? {
    defaults.string(forKey: storageKey).flatMap(SetupStore.Path.init(rawValue:))
  }

  static func remember(_ path: SetupStore.Path?, in defaults: UserDefaults = .standard) {
    if let path {
      defaults.set(path.rawValue, forKey: storageKey)
    } else {
      defaults.removeObject(forKey: storageKey)
    }
  }
}
