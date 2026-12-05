import SwiftUI

struct ContentView: View {
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var analytics: AnalyticsStore
  var telemetryBuildDetails: TelemetryBuildDetails
  var diagnostics: DiagnosticsStore
  var financeData: FinanceDataStore
  var spendingComparison: SpendingComparisonStore
  var appleCardConnection: AppleCardConnectionStore
  var firstRun: FirstRunStore?
  var financeKitSync: FinanceKitSyncStore
  var notificationManager: any InsightNotificationControlling
  var remoteAssistant: any RemoteAssistantClient
  var localAssistantHistory: any LocalAssistantHistory
  var transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  var localTransactionHistoryStoreFactory: TransactionHistoryStoreFactory
  var makeAssistantMessageID: () -> UUID
  var now: () -> Date

  @State private var selection: AppSection = .home
  @State private var connectionPresentation: ConnectionPresentation?

  var body: some View {
    appTabs
    .onChange(of: connection.status) { _, status in
      if status == .notConnected && connection.isSignedOut {
        connectionPresentation = nil
      } else if status == .connected && connectionPresentation == .signIn {
        connectionPresentation = nil
      }
    }
    .onChange(of: visibleScreen, initial: true) { _, screen in
      analytics.capture(.screenViewed(screen))
    }
    .modifier(ConnectionPresentationModifier(
      presentation: $connectionPresentation,
      subscriptionAccess: subscriptionAccess, connection: connection, analytics: analytics,
      telemetryBuildDetails: telemetryBuildDetails, diagnostics: diagnostics,
      financeKitSync: financeKitSync, wallet: appleCardConnection
    ))
    #if os(iOS)
    .fullScreenCover(isPresented: .constant(firstRun?.isFinished == false), onDismiss: routeAfterFirstRun) {
      if let firstRun { FirstRunView(store: firstRun) }
    }
    #endif
  }

  // Routes once the cover has dismissed, so a follow-up sheet can present.
  private func routeAfterFirstRun() {
    switch firstRun?.outcome {
    case .walletConnected:
      // Home shows the local Wallet spending comparison: the "wow" moment.
      selection = .home
    case .connectServer:
      // Sign-in shows the subscription first when there is no entitlement.
      connection.prepareServerSignIn()
      connectionPresentation = .signIn
    case .exploreDemo:
      connection.prepareDemoSignIn()
      connectionPresentation = .signIn
    case nil:
      break
    }
  }

  private var visibleScreen: UsageScreen {
    switch connectionPresentation {
    case .settings: return .connectionSettings
    case .signIn: return .signIn
    case nil: break
    }
    switch selection {
    case .home: return .overview
    case .activity: return .activity
    case .plan: return .budget
    case .chat: return .assistant
    case .more: return .more
    }
  }

  // Follows Sure on the web: Home holds the money you have, Plan holds what is
  // coming. Accounts has no tab; Home and More both lead to it.
  private var appTabs: some View {
    tabs.environment(\.accountNames, accountNames)
  }

  /// Sure's accounts and Wallet's, by identifier.
  private var accountNames: [UUID: String] {
    var names = Dictionary(appleCardConnection.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    for account in financeData.accounts { names[account.id] = account.name }
    return names
  }

  private var tabs: some View {
    TabView(selection: $selection) {
      Tab("Home", systemImage: "house", value: .home) {
        OverviewView(
          data: financeData,
          hasSyncAccess: hasBackendAccess,
          spendingComparison: spendingComparison,
          refreshWalletAccess: { await appleCardConnection.refresh() },
          notificationManager: notificationManager,
          transactionHistoryStoreFactory: transactionHistoryStoreFactory,
          accounts: accountsView
        )
        .id(connection.sessionGeneration)
      }

      Tab("Activity", systemImage: "arrow.left.arrow.right", value: .activity) {
        ActivityView(storeFactory: activityStoreFactory, accounts: accountsView)
          .id(ActivityIdentity(
            session: connection.sessionGeneration,
            usesSure: connection.connectedServerURL != nil,
            walletAccounts: appleCardConnection.accounts.count
          ))
      }

      Tab("Plan", systemImage: "calendar", value: .plan) {
        PlanView(
          data: financeData, hasSyncAccess: hasBackendAccess,
          serverOffer: FirstRunServerOffer.resolve(
            hasAccess: subscriptionAccess.hasAccess, plans: subscriptionAccess.plans
          )
        )
          .id(connection.sessionGeneration)
      }

      Tab("Chat", systemImage: "bubble.left.and.bubble.right", value: .chat) {
        AssistantView(
          connection: connection,
          remoteAssistant: remoteAssistant,
          localAssistant: LocalAssistantService(financeData: financeData),
          localHistory: localAssistantHistory,
          makeMessageID: makeAssistantMessageID,
          now: now
        )
        .id(connection.sessionGeneration)
      }

      Tab("More", systemImage: "ellipsis.circle", value: .more) {
        MoreView(connection: connection, hasSyncAccess: hasBackendAccess, accounts: accountsView)
          .id(connection.sessionGeneration)
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .modifier(TabBarMinimizeModifier())
    .modifier(TabSwipeNavigationModifier { selection = selection.moving(by: $0) })
  }

  private var accountsView: AccountsView {
    AccountsView(
      data: financeData,
      hasSyncAccess: hasBackendAccess,
      appleCardConnection: appleCardConnection,
      transactionHistoryStoreFactory: transactionHistoryStoreFactory,
      localTransactionHistoryStoreFactory: localTransactionHistoryStoreFactory
    )
  }

  /// A connected Sure server lists every account it knows. Without one the
  /// list comes from Apple Wallet on this device, once Wallet shares accounts.
  private var activityStoreFactory: TransactionHistoryStoreFactory? {
    if connection.connectedServerURL != nil { return transactionHistoryStoreFactory }
    if !appleCardConnection.accounts.isEmpty { return localTransactionHistoryStoreFactory }
    return nil
  }

  /// What the Activity list is built from; a change starts it over.
  private struct ActivityIdentity: Hashable {
    var session: Int
    var usesSure: Bool
    var walletAccounts: Int
  }

  private var hasBackendAccess: Bool {
    subscriptionAccess.gate.isAllowed(for: connection.connectedServerURL)
  }
}
