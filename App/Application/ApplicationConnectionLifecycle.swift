import Foundation
import SureKit

@MainActor
final class ApplicationConnectionLifecycle: SureConnectionLifecycleHandling {
  weak var analytics: (any UsageAnalytics)?
  weak var diagnostics: (any DiagnosticsLogging)?
  private(set) var dataCleanupFailure: DataFailure?
  var clearOfflineResponses: () async throws -> Void = {}
  var clearAssistantHistory: () async throws -> Void = {}
  var clearMerchantLogos: () -> Void = {}
  var resetAppData: () throws -> Void = {}
  weak var notificationLifecycle: (any AuthenticationNotificationLifecycle)?
  weak var financeData: FinanceDataStore?
  weak var financeKitSync: FinanceKitSyncStore?
  weak var spendingComparison: SpendingComparisonStore?
  var financeKitPublisher: (any FinanceKitPublisherLifecycleHandling)?

  weak var appleCardConnection: AppleCardConnectionStore?
  weak var transactionEditing: TransactionEditingStore?
  var transactionHistoryFactories: [TransactionHistoryStoreFactory] = []

  func restoreInitialState(isExplicitlySignedOut: Bool) {
    // Sure session cleanup never revokes independent on-device Wallet access.
    if isExplicitlySignedOut {
      dataCleanupFailure = nil
      do { try financeKitPublisher?.blockBackgroundDelivery() }
      catch { reportCleanupFailure(.walletBackgroundDelivery) }
      financeData?.disconnect()
      Task {
        await clearDownloadedData()
        await clearFinanceKitPublisher()
      }
    }
  }

  func didConnect() async {
    financeKitSync?.resumeSession()
    await appleCardConnection?.refresh()
    await financeData?.restoreSnapshotIfAvailable()
    await financeData?.refresh()
    await spendingComparison?.refresh()
    await notificationLifecycle?.didConnect()
  }

  func prepareForConnectionChange() async {
    await financeKitSync?.prepareForSessionChange()
    clearMerchantLogos()
    await financeKitPublisher?.suspend()
    spendingComparison?.invalidate()
    financeData?.disconnect(preservingSnapshot: true)
    await notificationLifecycle?.prepareForConnectionChange()
  }

  func didFailConnectionChange() async {
    financeKitSync?.resumeSession()
    await financeKitPublisher?.resumeIfConfigured()
    await spendingComparison?.refresh()
  }

  func didCommitConnectionChange() async {
    dataCleanupFailure = nil
    await clearDownloadedData()
    await clearFinanceKitPublisher()
    financeKitSync?.resetForSessionChange()
    analytics?.resetIdentity()
    clearLocalData()
  }

  func prepareForLogout() async {
    await financeKitSync?.prepareForSessionChange()
    clearMerchantLogos()
    dataCleanupFailure = nil
    financeData?.disconnect()
    do { try await clearAssistantHistory() }
    catch { reportCleanupFailure(.appDataReset) }
    await clearDownloadedData()
    await clearFinanceKitPublisher()
    clearLocalData()
    await notificationLifecycle?.prepareForLogout()
  }

  private func clearDownloadedData() async {
    do { try await clearOfflineResponses() }
    catch { reportCleanupFailure(.offlineResponses) }
  }

  private func clearFinanceKitPublisher() async {
    do { try await financeKitPublisher?.disconnect() }
    catch { reportCleanupFailure(.walletPublisherDisconnect) }
  }

  /// Cleanup steps collapse into one user-facing failure, so the step that
  /// actually failed is only recoverable from diagnostics.
  private func reportCleanupFailure(_ operation: DiagnosticOperation) {
    dataCleanupFailure = .cleanup
    diagnostics?.log(.cleanupFailed(operation))
  }

  private func clearLocalData() {
    transactionEditing?.reset()
    spendingComparison?.invalidate()
    transactionHistoryFactories.forEach { $0.invalidateStores() }
  }

  func didLogOut() {
    analytics?.resetIdentity()
    clearLocalData()
    financeData?.disconnect()
    financeKitSync?.resetForSessionChange()
    do { try resetAppData() }
    catch { reportCleanupFailure(.appDataReset) }
  }
}
