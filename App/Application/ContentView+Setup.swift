import Foundation
import Observation

extension ContentView {
  /// Setup's steps, wired to the stores that do the work.
  func makeSetup(_ path: SetupStore.Path) -> SetupStore {
    let connection = connection
    let wallet = appleCardConnection
    let sync = financeKitSync
    let finance = financeData
    let access = subscriptionAccess
    let notifications = notificationManager
    let transactionTotal = transactionTotal
    let totals = SetupTotals()
    return SetupStore(path: path, environment: .init(
      hasAccess: { access.hasAccess },
      isSignedIn: { connection.status == .connected },
      serverProviders: serverProviders,
      walletCanBeAsked: { Self.walletSyncIsBuilt && wallet.isAvailable },
      walletAccess: {
        switch wallet.state {
        case .authorized: .allowed
        case .denied: .off
        default: .notAsked
        }
      },
      walletAccounts: { wallet.state == .authorized ? wallet.accounts.map(\.name) : [] },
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
        async let total = transactionTotal()
        await finance.refresh()
        totals.transactions = await total
        totals.isSettled = true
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
        let problem = finance.accountsError ?? finance.budgetError ?? finance.balanceSheetError
        return .init(
          accounts: finance.accounts.count,
          // The app only loads the last week; the row waits for the server's total.
          transactions: totals.transactions,
          budgets: finance.budgets.count, wallet: wallet.accounts.count, failed: failed,
          problem: failed.isEmpty ? nil : problem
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

/// What setup asked the server for itself, beyond what the stores hold.
@MainActor
@Observable
private final class SetupTotals {
  var transactions: Int?
  var isSettled = false
}
