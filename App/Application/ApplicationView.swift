import SwiftUI
import SureKit

struct ApplicationView: View {
  @Environment(\.scenePhase) private var scenePhase
  @State private var firstRun: FirstRunStore?
  @State private var selection: AppSection
  @State private var isPrerelease = false
  private let assembly: ApplicationAssembly

  init(
    assembly: ApplicationAssembly,
    configureNotifications: (NotificationManager, BackendAccessGate) -> Void
  ) {
    self.assembly = assembly
    let firstRun = assembly.makeFirstRun()
    _firstRun = State(initialValue: firstRun)
    // Start on the chosen tab before any screen loads data or records a view.
    let inSetup = firstRun != nil || SetupResume.path() != nil
    _selection = State(initialValue: inSetup ? .home : assembly.launchDestination.tab)
    configureNotifications(assembly.notifications, assembly.connection.accessGate)
  }

  var body: some View {
    let services = assembly.connection
    let connection = services.connection
    let finance = assembly.finance

    ContentView(
      selection: $selection,
      opensCameraOnLaunch: assembly.launchDestination == .camera,
      subscriptionAccess: services.subscriptionAccess,
      connection: connection,
      analytics: assembly.analytics,
      telemetryBuildDetails: assembly.telemetryBuildDetails,
      diagnostics: assembly.diagnostics,
      financeData: finance.financeData,
      spendingComparison: finance.spendingComparison,
      appleCardConnection: finance.appleCardConnection,
      firstRun: firstRun,
      financeKitSync: finance.financeKitSync,
      notificationManager: assembly.notifications,
      remoteAssistant: finance.remoteAssistant,
      localAssistantHistory: assembly.localAssistantHistory,
      transactionHistoryStoreFactory: finance.transactionHistoryStoreFactory,
      localTransactionHistoryStoreFactory: finance.localTransactionHistoryStoreFactory,
      transactionEditing: finance.transactionEditing,
      bills: finance.bills,
      bankConnections: finance.bankConnections,
      investments: finance.investments,
      rules: finance.rules,
      budgetOverview: finance.budgetOverview,
      accountValues: finance.accountValues,
      syncHistory: finance.syncStatus,
      tags: finance.tags,
      transfers: finance.transfers,
      dataTransfer: finance.dataTransfer,
      makeAssistantMessageID: { UUID() },
      now: { .now },
      checkServer: { await services.serverProbe.check($0) },
      connectionTroubleshooting: assembly.connectionTroubleshooting,
      transactionTotal: { try? await TransactionsAPIClient(transport: services.transport).totalCount() }
    )
    .environment(\.receiptStore, assembly.receipts)
    .environment(\.receiptActivity, connection.connectedSnapshotIdentity.map { identity in
      ReceiptActivity(connectionID: identity) {
        let history = await finance.transactionHistoryStoreFactory.client.latestDownloadedTransactions(accountID: nil)
        guard connection.connectedSnapshotIdentity == identity else { return [] }
        return history?.transactions ?? finance.financeData.transactions
      }
    })
    .environment(\.showsDeveloperSettings, isPrerelease)
    .environment(\.connectionTroubleshooting, assembly.connectionTroubleshooting)
    .task { isPrerelease = await PrereleaseBuild.detect() }
    .environment(\.merchantLogoImageCache, assembly.merchantLogos.images)
    .environment(\.merchantLogoLoader, assembly.merchantLogos.loader)
    .environment(\.merchantLogoGeneration, assembly.merchantLogos.generation)
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      await finance.appleCardConnection.refresh()
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        Task {
          await services.subscriptionAccess.refresh()
          #if FINANCEKIT_ENABLED
          if services.subscriptionAccess.hasAccess { await finance.financeKitSync.syncOnForeground() }
          #endif
        }
      }
    }
    .onChange(of: connection.completedLogOuts) {
      // Log Out (or deleting the account) starts first run again once its
      // app data reset has run, even when part of the cleanup failed: the
      // session is gone either way, and the failure stays on the Server row.
      // Building earlier would read preferences the reset is about to clear.
      firstRun = assembly.makeFirstRun(afterLogOut: true)
    }
    .onChange(of: services.subscriptionAccess.hasAccess, initial: true) { _, allowed in
      assembly.backendAccessChanged(allowed)
    }
    .onOpenURL { url in
      guard services.subscriptionAccess.hasAccess || connection.isDemoServer else { return }
      services.mobileSSOService.handleOpenURL(url)
    }
    // The account is managed on a Sure server only, and starts over with the session.
    .environment(\.accountManagement, connection.connectedServerURL == nil ? nil : finance.accountManagement)
    .onChange(of: connection.sessionGeneration) {
      finance.accountManagement.resetForSessionChange()
      assembly.merchantLogos.reset()
    }
  }
}
