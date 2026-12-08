import Foundation

@MainActor
struct FirstRunAssembly {
  /// Nil when first run should not appear: it already completed, a Sure
  /// connection is configured, or the platform has no full-screen launch.
  let store: FirstRunStore?

  /// `afterLogOut` starts first run again even when the app data reset that
  /// Log Out runs could not clear every preference.
  init(connection services: ConnectionAssembly, finance: FinanceAssembly, afterLogOut: Bool = false) {
    #if os(iOS)
    let preferences = UserDefaultsFirstRunPreferences()
    if afterLogOut { preferences.setHasCompletedFirstRun(false) }
    let isFirstRun = !preferences.hasCompletedFirstRun() && !services.connection.isConfigured
    guard isFirstRun || preferences.alwaysShowsFirstRun() else {
      store = nil
      return
    }
    let wallet = finance.appleCardConnection
    let subscriptionAccess = services.subscriptionAccess
    let walletOnly = WalletOnlyAccess()
    store = FirstRunStore(
      configuration: .resolve(
        preferences: preferences,
        locale: .autoupdatingCurrent,
        calendar: .autoupdatingCurrent,
        now: .now
      ),
      walletAvailable: wallet.isAvailable,
      walletComingSoon: !walletOnly.isOpen,
      openWalletEarly: { walletOnly.open() },
      serverOffer: {
        FirstRunServerOffer.resolve(hasAccess: subscriptionAccess.hasAccess, plans: subscriptionAccess.plans)
      },
      connectWallet: {
        await wallet.connect()
        return wallet.state == .authorized
      },
      markCompleted: { preferences.setHasCompletedFirstRun(true) }
    )
    #else
    store = nil
    #endif
  }
}
