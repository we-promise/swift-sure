import Foundation
import Observation
import SureKit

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
    let troubleshooting = connectionTroubleshooting
    // Enrollment reuses an existing publisher. A retry never grants consent.
    let uploadWallet: () async -> Void = {
      guard access.hasAccess, wallet.state == .authorized, !wallet.accounts.isEmpty,
            sync.consentAcknowledged, !sync.needsDisconnectRetry, !Task.isCancelled else { return }
      await sync.enroll(accounts: wallet.accounts)
      guard !Task.isCancelled else { return }
      await sync.sync()
      guard !Task.isCancelled else { return }
      await finance.refreshAccounts()
    }
    return SetupStore(path: path, environment: .init(
      hasAccess: { access.hasAccess },
      isSignedIn: {
        connection.status == .connected && connection.connectedServerURL != nil
          && connection.connectedServerURL == connection.serverWebsiteURL
      },
      checkServer: checkServer,
      recordServerCheck: { troubleshooting?.record($0) },
      troubleshootingDetails: { troubleshooting?.details ?? "" },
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
        let previous = connection.completedSignIns
        await connection.signInWithPassword()
        return connection.completedSignIns != previous && connection.isDemoServer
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
        if includesWallet { await uploadWallet() }
      },
      counts: {
        var failed: Set<SetupImportItem.Kind> = []
        if finance.accountsError != nil { failed.insert(.accounts) }
        if finance.transactionsError != nil { failed.insert(.transactions) }
        if finance.budgetError != nil { failed.insert(.budgets) }
        var canRetryWallet = false
        if path == .server {
          switch sync.state {
          case .failed:
            failed.insert(.wallet)
            canRetryWallet = wallet.state == .authorized && !wallet.accounts.isEmpty
              && sync.consentAcknowledged && !sync.needsDisconnectRetry && !sync.isBusy
          case .unavailable, .repairRequired: failed.insert(.wallet)
          default: break
          }
        }
        var notes: [SetupImportItem.Kind: String] = [:]
        if failed.contains(.wallet) { notes[.wallet] = Self.walletNote(sync) }
        let problem = finance.accountsError ?? finance.budgetError ?? finance.balanceSheetError
        return .init(
          accounts: finance.accounts.count,
          // The app only loads the last week; the row waits for the server's total.
          transactions: totals.transactions,
          budgets: finance.budgets.count, wallet: wallet.accounts.count, failed: failed,
          problem: failed.isEmpty ? nil : problem, notes: notes, canRetryWallet: canRetryWallet
        )
      },
      retryWalletSync: uploadWallet
    ))
  }

  /// Why Wallet did not reach the server, for its row in the import.
  private static func walletNote(_ sync: FinanceKitSyncStore) -> String {
    guard walletCanReachAServer else {
      return String(localized: "Your accounts were read, but this test build can’t send Wallet to a server.")
    }
    switch sync.state {
    case .unavailable:
      return sync.unavailableReason == .subscriptionMissing
        ? String(localized: "Wallet sync needs an active subscription on this iPhone.")
        : String(localized: "Your Sure server says Wallet sync isn’t available.")
    case .repairRequired:
      return String(localized: "Wallet sync needs a repair. Open Accounts to fix it.")
    case .failed(let message):
      return message
    default:
      return String(localized: "Wallet sync couldn’t finish.")
    }
  }

  /// False in builds signed without the shared container Wallet sync keeps
  /// its uploads in.
  private static var walletCanReachAServer: Bool {
    #if FINANCEKIT_ENABLED
    (try? FinanceKitPublisherEnvironment.live()) != nil
    #else
    false
    #endif
  }

  private static var walletSyncIsBuilt: Bool {
    #if FINANCEKIT_ENABLED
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
