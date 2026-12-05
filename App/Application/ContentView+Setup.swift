import Foundation

extension ContentView {
  /// Setup's steps, wired to the stores that do the work.
  func makeSetup(_ path: SetupStore.Path) -> SetupStore {
    let connection = connection
    let wallet = appleCardConnection
    let sync = financeKitSync
    let finance = financeData
    let access = subscriptionAccess
    let notifications = notificationManager
    return SetupStore(path: path, environment: .init(
      hasAccess: { access.hasAccess },
      isSignedIn: { connection.status == .connected },
      serverProviders: serverProviders,
      walletCanBeAsked: { Self.walletSyncIsBuilt && wallet.isAvailable },
      connectWallet: {
        await wallet.connect()
        guard wallet.state == .authorized, !wallet.accounts.isEmpty else { return false }
        // The Wallet step says what is shared and with whom; allowing it is the consent.
        sync.requestConsentChange(true)
        return sync.consentAcknowledged
      },
      allowNotifications: { await notifications.enableInsightNotifications() },
      signInToDemo: {
        connection.prepareDemoSignIn()
        await connection.signInWithPassword()
        return connection.status == .connected
      },
      runImport: { path, includesWallet in
        guard path != .wallet else {
          await wallet.refresh()
          return
        }
        await finance.refresh()
        guard includesWallet else { return }
        await sync.enroll(accounts: wallet.accounts)
        await sync.sync()
        await finance.refreshAccounts()
      },
      counts: {
        var failed: Set<SetupImportItem.Kind> = []
        if finance.accountsError != nil { failed.insert(.accounts) }
        if finance.transactionsError != nil { failed.insert(.transactions) }
        if finance.budgetError != nil { failed.insert(.budgets) }
        if path == .server {
          switch sync.state {
          case .failed, .unavailable, .repairRequired: failed.insert(.wallet)
          default: break
          }
        }
        return .init(
          accounts: finance.accounts.count, transactions: finance.transactions.count,
          budgets: finance.budgets.count, wallet: wallet.accounts.count, failed: failed
        )
      }
    ))
  }

  private static var walletSyncIsBuilt: Bool {
    #if os(iOS) && FINANCEKIT_ENABLED
    true
    #else
    false
    #endif
  }
}
