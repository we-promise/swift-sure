import Foundation

@MainActor
struct FirstRunAssembly {
  /// Nil when first run should not appear: it already completed, a Sure
  /// connection is configured, or the platform has no full-screen launch.
  let store: FirstRunStore?

  /// `afterLogOut` starts first run again even when the app data reset that
  /// Log Out runs could not clear every preference.
  init(connection services: ConnectionAssembly, finance: FinanceAssembly, afterLogOut: Bool = false) {
    let wallet = finance.appleCardConnection
    let subscriptionAccess = services.subscriptionAccess
    store = Self.makeStore(
      defaults: .standard,
      isConfigured: services.connection.isConfigured,
      afterLogOut: afterLogOut,
      walletAvailable: wallet.isAvailable,
      serverOffer: {
        FirstRunServerOffer.resolve(hasAccess: subscriptionAccess.hasAccess, plans: subscriptionAccess.plans)
      },
      connectWallet: {
        await wallet.connect()
        return wallet.state == .authorized
      }
    )
  }

  /// Reads the first-run preferences and Wallet early access from `defaults`
  /// when called, so it must run after Log Out's reset, not before.
  static func makeStore(
    defaults: UserDefaults,
    isConfigured: Bool,
    afterLogOut: Bool,
    walletAvailable: Bool,
    serverOffer: @escaping () -> FirstRunServerOffer,
    connectWallet: @escaping () async -> Bool
  ) -> FirstRunStore? {
    let preferences = UserDefaultsFirstRunPreferences(defaults: defaults)
    if afterLogOut { preferences.setHasCompletedFirstRun(false) }
    let isFirstRun = !preferences.hasCompletedFirstRun() && !isConfigured
    guard isFirstRun || preferences.alwaysShowsFirstRun() else { return nil }
    let walletOnly = WalletOnlyAccess(defaults: defaults)
    return FirstRunStore(
      configuration: .resolve(
        preferences: preferences,
        locale: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent,
        now: .now
      ),
      walletAvailable: walletAvailable,
      walletComingSoon: !walletOnly.isOpen,
      openWalletEarly: { walletOnly.open() },
      serverOffer: serverOffer,
      connectWallet: connectWallet,
      markCompleted: { preferences.setHasCompletedFirstRun(true) }
    )
  }
}
