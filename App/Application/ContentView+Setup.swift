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
    let selectedAccounts: () -> [LocalFinancialAccount]? = {
      guard access.hasAccess, wallet.state == .authorized, sync.consentAcknowledged,
            !sync.needsDisconnectRetry else { return nil }
      return totals.selection?.accounts(in: wallet.accounts, connectionID: connection.connectedSnapshotIdentity)
    }
    let uploadWallet: () async -> Void = {
      guard !Task.isCancelled else { return }
      totals.walletResult = .incomplete
      guard let accounts = selectedAccounts() else { return }
      guard !sync.isBusy else { totals.walletResult = .busy; return }
      await sync.enroll(accounts: accounts)
      guard !Task.isCancelled, selectedAccounts() != nil else { return }
      let result = await sync.sync()
      guard !Task.isCancelled, selectedAccounts() != nil else { return }
      totals.walletResult = result
      guard result == .completed else { return }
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
      walletCanBeAsked: { Self.walletSyncIsBuilt && sync.previewAvailable && wallet.isAvailable },
      walletAccess: {
        switch wallet.state {
        case .authorized: .allowed
        case .denied: .off
        default: .notAsked
        }
      },
      walletAccounts: {
        guard wallet.state == .authorized else { return [] }
        return (path == .wallet ? wallet.accounts : selectedAccounts() ?? []).map(\.name)
      },
      connectWallet: {
        guard let id = connection.connectedSnapshotIdentity else { return false }
        if wallet.state == .authorized { await wallet.refresh() }
        else { await wallet.connect() }
        guard wallet.state == .authorized, !wallet.accounts.isEmpty,
              !Task.isCancelled, id == connection.connectedSnapshotIdentity else { return false }
        return true
      },
      reviewWallet: {
        guard access.hasAccess, wallet.state == .authorized else { return nil }
        return sync.review(accounts: wallet.accounts)
      },
      approveWallet: { review, ids in
        guard access.hasAccess, wallet.state == .authorized,
              let selected = review.selection(ids, from: wallet.accounts),
              sync.approve(review, selected: ids, accounts: wallet.accounts) else { return false }
        totals.selection = SetupWalletSelection(accounts: selected, connectionID: review.connectionID)
        return true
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
        if includesWallet { await uploadWallet() }
      },
      counts: {
        var failed: Set<SetupImportItem.Kind> = []
        if finance.accountsError != nil { failed.insert(.accounts) }
        if finance.transactionsError != nil { failed.insert(.transactions) }
        if finance.budgetError != nil { failed.insert(.budgets) }
        var canRetryWallet = false
        var walletPending = false
        var notes: [SetupImportItem.Kind: String] = [:]
        if path == .server, totals.selection != nil {
          let result = totals.walletResult.forSetup(currentState: sync.state)
          switch result {
          case .completed: break
          case .importing(let receipt):
            if !receipt.completed || selectedAccounts() == nil {
              walletPending = true
              notes[.wallet] = String(localized: "Sure is still importing your Wallet data.")
            }
          case .busy:
            walletPending = true
            notes[.wallet] = String(localized: "Another Wallet sync is running. Try again shortly.")
          case .incomplete:
            failed.insert(.wallet)
            notes[.wallet] = Self.walletNote(sync)
          }
          canRetryWallet = (result == .busy || result == .incomplete)
            && selectedAccounts() != nil && !sync.isBusy && sync.state != .repairRequired && sync.state != .unavailable
        }
        let problem = finance.accountsError ?? finance.budgetError ?? finance.balanceSheetError
        return .init(
          accounts: finance.accounts.count,
          // The app only loads the last week; the row waits for the server's total.
          transactions: totals.transactions,
          budgets: finance.budgets.count, wallet: totals.selection?.ids.count ?? wallet.accounts.count, failed: failed,
          problem: failed.isEmpty ? nil : problem, notes: notes, canRetryWallet: canRetryWallet, walletPending: walletPending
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

extension FinanceKitSyncStore.SyncResult {
  @MainActor
  func forSetup(currentState: FinanceKitSyncStore.State) -> Self {
    if case .importing(let receipt) = self, !receipt.completed, currentState == .repairRequired {
      return .incomplete
    }
    return self
  }
}

/// What setup asked the server for itself, beyond what the stores hold.
@MainActor
@Observable
private final class SetupTotals {
  var transactions: Int?
  var selection: SetupWalletSelection?
  var walletResult = FinanceKitSyncStore.SyncResult.incomplete
}

/// Use fresh balances, but never expand a sharing decision to new accounts or another session.
struct SetupWalletSelection {
  let ids: Set<UUID>
  private let connectionID: String

  init(accounts: [LocalFinancialAccount], connectionID: String) {
    ids = Set(accounts.map(\.id))
    self.connectionID = connectionID
  }

  func accounts(in current: [LocalFinancialAccount], connectionID: String?) -> [LocalFinancialAccount]? {
    guard self.connectionID == connectionID, !ids.isEmpty else { return nil }
    let selected = current.filter { ids.contains($0.id) }
    guard selected.count == ids.count, Set(selected.map(\.id)) == ids else { return nil }
    return selected
  }
}
