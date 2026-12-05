import Foundation

/// Whether Apple Wallet may be used without a Sure server.
///
/// That mode is not ready for everyone, so it reads "Coming soon" until this
/// is switched on: five taps on the row in first run, the switch in
/// Diagnostics, or the launch argument `-sureWalletOnlyEarlyAccess YES`.
/// Wallet next to a connected Sure server is never held back by this.
struct WalletOnlyAccess: @unchecked Sendable {
  static let storageKey = "sureWalletOnlyEarlyAccess"

  var defaults: UserDefaults = .standard

  var isOpen: Bool { defaults.bool(forKey: Self.storageKey) }

  func open() { defaults.set(true, forKey: Self.storageKey) }
}
