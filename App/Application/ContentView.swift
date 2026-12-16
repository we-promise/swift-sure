import SwiftUI

struct ContentView: View {
  @Environment(\.receiptStore) private var receipts
  @Binding var selection: AppSection
  var opensCameraOnLaunch: Bool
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
  var investments: InvestmentsStore? = nil
  var rules: RulesStore? = nil
  var budgetOverview: BudgetOverviewStore? = nil
  var accountValues: AccountValuesStoreFactory? = nil
  var syncHistory: SyncStatusStore? = nil
  var tags: TagsStore? = nil
  var transfers: TransfersStore? = nil
  var dataTransfer: DataTransferAssembly? = nil
  var makeAssistantMessageID: () -> UUID
  var now: () -> Date
  var checkServer: (String) async -> ServerCheck = { _ in
    ServerCheck(providers: [], report: ServerCheckReport(attempts: 1, duration: .zero))
  }
  /// Nil where nothing records connection checks, as in the UI test host.
  var connectionTroubleshooting: ConnectionTroubleshooting? = nil
  /// Every transaction on the server, not only the recent ones the app loads.
  var transactionTotal: () async -> Int? = { nil }

  @State private var connectionPresentation: ConnectionPresentation?
  @State private var setup: SetupStore?
  @AppStorage(WalletAccessCheck.storageKey) private var walletWasWorking = false
  @AppStorage(PrivacyMode.storageKey) private var hidesAmounts = false
  /// What to present once the setup cover has come down.
  @State private var afterSetup: ConnectionPresentation?
  /// The kind of sync problem the person swiped away, hidden until it changes.
  @State private var hiddenSyncKind: Int?
  @State private var showsSyncDetails = false

  var body: some View {
    appTabs
    .onChange(of: connection.isSignedOut) { wasSignedOut, isSignedOut in
      // First run comes back over Home, not over the page Log Out was on.
      if !wasSignedOut && isSignedOut { selection = .home }
    }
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
    .fullScreenCover(isPresented: .constant(coverIsUp), onDismiss: presentAfterSetup) { cover }
    .onChange(of: firstRun?.outcome) { _, outcome in beginSetup(after: outcome) }
    .onChange(of: setup?.path) { _, path in SetupResume.remember(path) }
    .onAppear(perform: resumeSetup)
    .modifier(ReceiptScanPresentation(selection: $selection, automatic: opensCameraOnLaunch) {
      // A restored setup can precede the first render of its cover.
      coverIsUp || SetupResume.path() != nil || connectionPresentation != nil || afterSetup != nil
        || showsSyncDetails || connection.pendingSSOOnboarding != nil
        || connection.status == .connecting || connection.status == .requiresSecondFactor
    })
    .environment(\.hidesAmounts, hidesAmounts)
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

  /// Signing in always starts setup. The optional and the sheet fallback go
  /// with `SignInView` (see Docs/SetupFlow.md).
  private var startSetup: (() -> Void)? {
    return {
      connection.prepareServerSignIn()
      setup = makeSetup(.server)
    }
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
    setup?.close()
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
      .environment(\.receiptAccountKinds, Dictionary(financeData.accounts.map { ($0.id, $0.kind) },
                                                    uniquingKeysWith: { first, _ in first }))
      // Transactions are changed, and bills kept, on a Sure server only.
      .environment(\.transactionEditing, connection.connectedServerURL == nil ? nil : transactionEditing)
      .environment(\.billsStore, connection.connectedServerURL == nil ? nil : bills)
      .environment(\.investmentsStore, connection.connectedServerURL == nil ? nil : investments)
      .environment(\.rulesStore, connection.connectedServerURL == nil ? nil : rules)
      .environment(\.budgetOverviewStore, connection.connectedServerURL == nil ? nil : budgetOverview)
      .environment(\.accountValues, connection.connectedServerURL == nil ? nil : accountValues)
      .environment(\.syncStatus, connection.connectedServerURL == nil ? nil : syncHistory)
      .environment(\.tagsStore, connection.connectedServerURL == nil ? nil : tags)
      .environment(\.transfersStore, connection.connectedServerURL == nil ? nil : transfers)
      .dataTransfer(connection.connectedServerURL == nil ? nil : dataTransfer)
      .onChange(of: connection.sessionGeneration) {
        bills?.reset()
        bankConnections?.reset()
        investments?.reset()
        rules?.reset()
        budgetOverview?.reset()
        syncHistory?.reset()
        tags?.reset()
        transfers?.reset()
        dataTransfer?.reset()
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
        .modifier(syncStatus)
      }

      Tab("Activity", image: "TabActivity", value: .activity) {
        ActivityView(storeFactory: activityStoreFactory, accounts: accountsView)
          .id(ActivityIdentity(
            session: connection.sessionGeneration,
            usesSure: connection.connectedServerURL != nil,
            walletAccounts: appleCardConnection.accounts.count
          ))
          .modifier(syncStatus)
      }

      Tab("Plan", image: "TabPlan", value: .plan) {
        PlanView(
          data: financeData, hasSyncAccess: hasBackendAccess,
          serverOffer: FirstRunServerOffer.resolve(
            hasAccess: subscriptionAccess.hasAccess, plans: subscriptionAccess.plans
          )
        )
          .id(connection.sessionGeneration)
          .modifier(syncStatus)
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
          .modifier(syncStatus)
      }
      .badge(receipts?.reviewCount ?? 0)
    }
    .modifier(ReceiptMatching(recent: financeData.transactions))
    .tabViewStyle(.sidebarAdaptable)
    .modifier(TabBarMinimizeModifier())
    .sheet(isPresented: $showsSyncDetails) {
      SyncStatusSheet(status: financeData.syncStatus, retry: retrySync, fix: fixSync)
    }
    .onChange(of: financeData.syncStatus.isCurrent) { _, isCurrent in
      // A problem that comes back after a clean read is news again.
      if isCurrent { hiddenSyncKind = nil }
    }
    .modifier(TabSwipeNavigationModifier { selection = selection.moving(by: $0) })
  }

  /// Chat is left out: it is not Sure's financial data, and its composer
  /// sits where the capsule would.
  private var syncStatus: SyncStatusAccessory {
    SyncStatusAccessory(
      status: financeData.syncStatus, hiddenKind: $hiddenSyncKind,
      retry: retrySync, showDetails: { showsSyncDetails = true }
    )
  }

  private func retrySync() async {
    async let finance: () = financeData.refresh()
    async let spending: () = spendingComparison.refresh()
    async let lists: () = transactionHistoryStoreFactory.reloadStores()
    _ = await (finance, spending, lists)
  }

  private func fixSync(_ status: SyncStatus) {
    switch status {
    case .paused: connectionPresentation = .settings
    case .signInNeeded:
      if let startSetup { startSetup() } else { connectionPresentation = .signIn }
    case .current, .downloadedBalance, .offline, .behind: break
    }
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
