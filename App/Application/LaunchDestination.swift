import Foundation

/// Camera opens over Home. It is a launch action, not a sixth tab.
enum LaunchDestination: String, CaseIterable {
  case home, camera, activity, plan, chat, more

  var tab: AppSection {
    switch self {
    case .home, .camera: .home
    case .activity: .activity
    case .plan: .plan
    case .chat: .chat
    case .more: .more
    }
  }

  static let storageKey = "launchDestination"
  static let legacyCameraKey = "openReceiptCameraOnLaunch"

  static func load(from defaults: UserDefaults) -> Self {
    if let stored = defaults.string(forKey: storageKey) {
      return Self(rawValue: stored) ?? .home
    }
    guard defaults.object(forKey: legacyCameraKey) != nil else { return .home }
    let destination: Self = defaults.bool(forKey: legacyCameraKey) ? .camera : .home
    defaults.set(destination.rawValue, forKey: storageKey)
    defaults.removeObject(forKey: legacyCameraKey)
    return destination
  }
}
