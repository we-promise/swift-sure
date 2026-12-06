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
  /// Nil where nothing can be written, as in the UI test host.
  var transactionEditing: TransactionEditingStore? = nil
  var bills: BillsStore? = nil
  var bankConnections: BankConnectionsStore? = nil
  var rules: RulesStore? = nil
  var budgetOverview: BudgetOverviewStore? = nil
  var makeAssistantMessageID: () -> UUID
  var now: () -> Date
  var serverProviders: (String) async -> [SSOProvider]? = { _ in [] }
  /// Every transaction on the server, not only the recent ones the app loads.
  var transactionTotal: () async -> Int? = { nil }

  @State private var selection: AppSection = .home
  @State private var connectionPresentation: ConnectionPresentation?
  @State private var setup: SetupStore?
  @AppStorage(WalletAccessCheck.storageKey) private var walletWasWorking = false
  /// What to present once the setup cover has come down.
  @State private var afterSetup: ConnectionPresentation?

  var body: some View {
    appTabs
    .onChange(of: connection.status) { _, status in
      if status == .notConnected && connection.isSignedOut {
        connectionPresentation = nil
      } else if status == .connected && connectionPresentation == .signIn {
        connectionPresentation = nil
      }
    }
    .onChange(of: appleCardConnection.state, initial: true) { _, state in
      // Remember Wallet working, so losing it later can be noticed.
      if state == .authorized, !appleCardConnection.accounts.isEmpty { walletWasWorking = true }
    }
    .onChange(of: visibleScreen, initial: true) { _, screen in
      analytics.capture(.screenViewed(screen))
    }
    .modifier(ConnectionPresentationModifier(
      presentation: $connectionPresentation,
      subscriptionAccess: subscriptionAccess, connection: connection, analytics: analytics,
      telemetryBuildDetails: telemetryBuildDetails, diagnostics: diagnostics,
      wallet: appleCardConnection, startSetup: startSetup
    ))
    #if os(iOS)
    .fullScreenCover(isPresented: .constant(coverIsUp), onDismiss: presentAfterSetup) { cover }
    .onChange(of: firstRun?.outcome) { _, outcome in beginSetup(after: outcome) }
    .onChange(of: setup?.path) { _, path in SetupResume.remember(path) }
    .onAppear(perform: resumeSetup)
    #endif
  }

  private var walletProblem: WalletAccessCheck.Problem? {
    WalletAccessCheck.problem(
      wasWorking: walletWasWorking, wallet: appleCardConnection.state,
      accountCount: appleCardConnection.accounts.count,
      sync: connection.connectedServerURL == nil ? .idle : financeKitSync.state
    )
  }

  /// First run and setup share one cover, so choosing a way to start leads
  /// straight into its steps without the app showing in between.
  private var coverIsUp: Bool {
    setup != nil || firstRun?.isClosed == false
  }

  @ViewBuilder private var cover: some View {
    if let setup {
      SetupView(
        store: setup, subscriptionAccess: subscriptionAccess, connection: connection,
        close: closeSetup, finish: finishSetup, showOtherWays: {
          afterSetup = .settings
          finishSetup()
        }
      )
    } else if let firstRun {
      FirstRunView(store: firstRun)
    }
  }

  /// Nil off iOS, where sign-in stays a sheet.
  private var startSetup: (() -> Void)? {
    #if os(iOS)
    return {
      connection.prepareServerSignIn()
      setup = makeSetup(.server)
    }
    #else
    return nil
    #endif
  }

  /// Setup was under way when the app was last closed: carry on with it.
  private func resumeSetup() {
    guard setup == nil, let path = SetupResume.path() else { return }
    if path == .server { connection.prepareServerSignIn() }
    setup = makeSetup(path)
  }

  private func beginSetup(after outcome: FirstRunStore.Outcome?) {
    guard let outcome, setup == nil else { return }
    switch outcome {
    case .walletConnected: setup = makeSetup(.wallet)
    case .exploreDemo: setup = makeSetup(.demo)
    case .connectServer:
      connection.prepareServerSignIn()
      setup = makeSetup(.server)
    }
  }

  /// Out of setup before the end: back to the choice when first run is still
  /// behind it, otherwise back to the app.
  private func closeSetup() {
    connection.cancelAuthentication()
    setup = nil
    firstRun?.reopen()
  }

  private func finishSetup() {
    setup = nil
    firstRun?.close()
    selection = .home
  }

  private func presentAfterSetup() {
    connectionPresentation = afterSetup
    afterSetup = nil
  }

  private var visibleScreen: UsageScreen {
    switch connectionPresentation {
    case .settings: return .connectionSettings
    case .signIn: return .signIn
    case nil: break
    }
    if setup != nil { return .signIn }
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
      // Transactions are changed, and bills kept, on a Sure server only.
      .environment(\.transactionEditing, connection.connectedServerURL == nil ? nil : transactionEditing)
      .environment(\.billsStore, connection.connectedServerURL == nil ? nil : bills)
      .environment(\.rulesStore, connection.connectedServerURL == nil ? nil : rules)
      .environment(\.budgetOverviewStore, connection.connectedServerURL == nil ? nil : budgetOverview)
      .onChange(of: connection.sessionGeneration) {
        bills?.reset()
        bankConnections?.reset()
        rules?.reset()
        budgetOverview?.reset()
      }
  }

  /// Sure's accounts and Wallet's, by identifier.
  private var accountNames: [UUID: String] {
    var names = Dictionary(appleCardConnection.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    for account in financeData.accounts { names[account.id] = account.name }
    return names
  }

  private var tabs: some View {
    TabView(selection: $selection) {
      Tab("Home", image: "TabHome", value: .home) {
        OverviewView(
          data: financeData,
          hasSyncAccess: hasBackendAccess,
          spendingComparison: spendingComparison,
          refreshWalletAccess: { await appleCardConnection.refresh() },
          notificationManager: notificationManager,
          transactionHistoryStoreFactory: transactionHistoryStoreFactory,
          accounts: accountsView,
          walletProblem: walletProblem,
          stopUsingWallet: { walletWasWorking = false }
        )
        .id(connection.sessionGeneration)
      }

      Tab("Activity", image: "TabActivity", value: .activity) {
        ActivityView(storeFactory: activityStoreFactory, accounts: accountsView)
          .id(ActivityIdentity(
            session: connection.sessionGeneration,
            usesSure: connection.connectedServerURL != nil,
            walletAccounts: appleCardConnection.accounts.count
          ))
      }

      Tab("Plan", image: "TabPlan", value: .plan) {
        PlanView(
          data: financeData, hasSyncAccess: hasBackendAccess,
          serverOffer: FirstRunServerOffer.resolve(
            hasAccess: subscriptionAccess.hasAccess, plans: subscriptionAccess.plans
          )
        )
          .id(connection.sessionGeneration)
      }

      Tab("Chat", image: "TabChat", value: .chat) {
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

      Tab("More", image: "TabMore", value: .more) {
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
      localTransactionHistoryStoreFactory: localTransactionHistoryStoreFactory,
      walletSync: financeKitSync,
      bankConnections: connection.connectedServerURL == nil ? nil : bankConnections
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
