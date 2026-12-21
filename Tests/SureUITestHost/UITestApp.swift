import SwiftUI
import Observation
import SureKit

/// UI tests use in-memory fixtures. The receipts-live preview opts into the
/// device scanner and a protected local library, with no real server or SDKs.
@main
struct UITestApp: App {
  private let scenario: String
  private let connection: FixtureConnection
  private let client: FixtureClient
  private let finance: FinanceDataStore
  private let wallet: AppleCardConnectionStore
  private let comparison: SpendingComparisonStore
  private let factory: TransactionHistoryStoreFactory
  private let analytics: AnalyticsStore
  private let subscriptionAccess: SubscriptionAccessStore
  private let sureConnection: SureConnection
  private let telemetryBuildDetails: TelemetryBuildDetails
  private let bankConnections: BankConnectionsStore?
  private let receiptStore: ReceiptStore?
  private let receiptEditing: TransactionEditingStore?
  private let receiptLaunch = ReceiptScanLaunch()
  private let launchDestination: LaunchDestination
  private let receiptCamera: ReceiptCamera
  private let receiptPreferences: UserDefaults
  @State private var receiptTab = AppSection.more
  @AppStorage(PrivacyMode.storageKey) private var hidesAmounts = false
  @State private var compactFixture = false
  @State private var showsSyncDetails = false

  init() {
    SureTheme.applyBarFonts()
    // UI tests set the environment. A launch argument (`-SURE_SCENARIO name`)
    // does the same for opening a scenario by hand.
    let scenario = ProcessInfo.processInfo.environment["SURE_SCENARIO"]
      ?? UserDefaults.standard.string(forKey: "SURE_SCENARIO")
      ?? (Bundle.main.object(forInfoDictionaryKey: "SureFixtureScenario") as? String) ?? "onboarding"
    self.scenario = scenario
    let live = scenario == "receipts-live"
    let captures = live ? ReceiptFiles(directory: URL.applicationSupportDirectory.appending(path: "preview.receipts")) : nil
    let receipts = scenario.hasPrefix("receipts") ? FixtureReceipts(
      date: FixtureClient.date, large: live || scenario == "receipts-library", captures: captures
    ) : nil
    receiptStore = receipts.map {
      ReceiptStore(storage: $0, reader: $0, now: { live ? .now : FixtureClient.date })
    }
    let preferences = UserDefaults(suiteName: "am.sure.uitest-host.\(scenario)") ?? .standard
    receiptPreferences = preferences
    if ProcessInfo.processInfo.environment["RESET_LAUNCH_DESTINATION"] == "1" {
      preferences.removeObject(forKey: LaunchDestination.storageKey)
      preferences.removeObject(forKey: LaunchDestination.legacyCameraKey)
    }
    launchDestination = LaunchDestination.load(from: preferences)
    if scenario == "receipts-launch" { _receiptTab = State(initialValue: launchDestination.tab) }
    if scenario == "receipts-shortcut" { receiptLaunch.requestScan() }
    if let receipts, !live {
      receiptCamera = ReceiptCamera(authorize: { scenario != "receipts-unavailable" }) { finish in
        AnyView(FixtureReceiptCamera(library: receipts, finish: finish))
      }
    } else {
      receiptCamera = .live
    }
    receiptEditing = ["receipts", "receipts-launch", "receipts-library", "receipts-live"].contains(scenario)
      ? TransactionEditingStore(client: FixtureReceiptEditing(), accounts: { [] }, didChange: { _ in }) : nil
    let connection = FixtureConnection(preview: scenario == "onboarding" || scenario == "plan-setup")
    let client = FixtureClient(failFirst: scenario == "failure", syncedWallet: scenario == "wallet-synced")
    let wallet = AppleCardConnectionStore(connector: FixtureWallet(isAvailable: scenario != "more-empty"))
    client.layoutScenario = scenario
    client.holdReads = UserDefaults.standard.bool(forKey: "SURE_HOLD_READS")
    client.insightDismissalFailure = scenario.contains("failure")
    client.holdsInsightDismissal = scenario.contains("pending")
    client.showInsights = scenario.hasPrefix("insight-dismissal")
    client.showsActivity = scenario.hasPrefix("activity") || receiptStore != nil
    client.showsFinances = scenario.hasPrefix("home") || scenario == "plan" || scenario.hasPrefix("more") || scenario == "receipts-launch"
    if scenario == "smoke" {
      client.showsFinances = true
      client.showsActivity = true
      client.showsLinkedAccounts = true
    }
    client.downloadedBalance = scenario == "home-downloaded"
    client.unavailableBalance = scenario == "home-unavailable"
    client.showInsights = client.showInsights || client.showsFinances
    self.connection = connection; self.client = client; self.wallet = wallet
    finance = FinanceDataStore(connection: connection, client: client, calendar: .current,
      now: { FixtureClient.date }, summaries: client.showsFinances ? client : nil, syncInsights: { _ in })
    comparison = SpendingComparisonStore(client: client, connection: connection, calendar: .current,
      now: { FixtureClient.date }, walletClient: client, walletAccess: wallet)
    factory = TransactionHistoryStoreFactory(client: client, calendar: .current, now: { FixtureClient.date })
    analytics = AnalyticsStore(preferences: FixtureAnalyticsPreferences(), client: FixtureAnalyticsClient())
    subscriptionAccess = SubscriptionAccessStore(
      service: FixtureSubscriptionService(
        isEntitled: scenario == "sign-in-no-server" || scenario.hasPrefix("settings-paid") || scenario == "subscription-active",
        offersChoice: scenario == "subscription-choice" || scenario == "setup-step-subscribe"),
      gate: BackendAccessGate(now: { Date(timeIntervalSince1970: 0) }),
      waitUntil: { _ in throw CancellationError() }
    )
    sureConnection = SureConnection(
      initialState: SureConnectionInitialState(
        serverURL: ((scenario.hasPrefix("sign-in-") && scenario != "sign-in-no-server")
          || scenario.hasPrefix("setup-sign-in-") || scenario == "connection-routing")
          ? SureDemoServer.baseURL.absoluteString : "",
        credentials: StoredCredentialSnapshot(session: nil),
        isExplicitlySignedOut: true, requestContext: nil, initializationError: nil
      ),
      authentication: FixtureAuthentication(canLogOut: scenario == "settings-locked", requiresSecondFactor: scenario.hasPrefix("sign-in-mfa"),
        connected: scenario == "assistant-history")
    )
    telemetryBuildDetails = TelemetryBuildDetails(
      postHogProjectToken: "phc_ui_fixture",
      sentryDSN: URL(string: "https://publickey@o1.ingest.example/42")
    )
    client.showsLinkedAccounts = scenario == "accounts-connections"
    bankConnections = scenario == "accounts-connections"
      ? BankConnectionsStore(client: FixtureBankConnections()) : nil
    if scenario.hasPrefix("sign-in-progress") || scenario.hasPrefix("sign-in-mfa") { sureConnection.prepareDemoSignIn() }
  }

  var body: some Scene {
    WindowGroup {
      if scenario == "smoke" {
        FixtureOnboarding(finance: finance, comparison: comparison, factory: factory, wallet: wallet)
      } else if scenario.hasPrefix("insight-dismissal") {
        FixtureInsightTabs(finance: finance, client: client)
        .preferredColorScheme(scenario.hasSuffix("dark") ? .dark : .light)
        .task { await finance.refresh() }
      } else if scenario == "merchant-logos" {
        FixtureMerchantLogos()
      } else if scenario == "assistant-history" {
        FixtureAssistantTabs(connection: sureConnection)
      } else if scenario.hasPrefix("activity") {
        TabView {
          Tab("Activity", systemImage: "arrow.left.arrow.right") {
            ActivityView(storeFactory: factory, accounts: AccountsView(data: finance,
              hasSyncAccess: connection.isConfigured, appleCardConnection: wallet,
              transactionHistoryStoreFactory: factory, localTransactionHistoryStoreFactory: factory))
          }
          Tab("Chat", systemImage: "bubble.left.and.bubble.right") {
            Text("Chat fixture")
          }
        }
        .frame(width: compactFixture || scenario == "activity-move" ? 390 : nil)
        .overlay(alignment: .bottomLeading) {
          if scenario == "activity-resize" {
            Button("Resize activity") { compactFixture.toggle() }
          } else if scenario == "activity-move" {
            Button("Move beyond window") {
              var row = FixtureActivity.transactions[0]
              guard let date = try? LocalDate(year: 2020, month: 1, day: 1) else { return }
              row.date = date
              factory.apply(.saved(row))
            }
          }
        }
      } else if scenario == "first-run" {
        FirstRunView(store: FirstRunStore(
          configuration: .init(region: .unitedStates, currentMonth: "December", previousMonth: "November"),
          walletAvailable: true, walletComingSoon: true, serverOffer: { .unknown },
          connectWallet: { false }, markCompleted: {}
        ))
      } else if scenario.hasPrefix("setup-sign-in-") {
        SetupSignInStep(connection: sureConnection, providers: [.apple, .google],
          leading: .back({}), showSignUp: {})
          .preferredColorScheme(scenario.hasSuffix("dark") ? .dark : .light)
      } else if scenario.hasPrefix("setup-step-") {
        FixtureSetup(step: String(scenario.dropFirst("setup-step-".count)),
          subscriptionAccess: subscriptionAccess, connection: sureConnection)
      } else if scenario.hasPrefix("setup-sky-") {
        SetupCanvas(sky: ["forest": SureSky.forest, "mint": .mint, "lagoon": .lagoon, "dusk": .dusk][
          String(scenario.dropFirst("setup-sky-".count))] ?? .forest)
      } else if scenario == "setup-import-failed" {
        SetupImportView(readItems: { [.init(kind: .accounts, state: .failed)] },
          problem: "The server didn’t respond.", proceed: {})
      } else if scenario == "setup-import-wallet-pending" {
        SetupImportView(readItems: { [
          .init(kind: .accounts, state: .done(count: 1)),
          .init(kind: .wallet, state: .pending, note: "Sure is still importing your Wallet data.")
        ] }, proceed: {})
      } else if scenario.hasPrefix("setup-import") {
        SetupImportView(
          readItems: { scenario.hasPrefix("setup-import-done")
            ? [SetupImportItem(kind: .accounts, state: .done(count: 4)),
               SetupImportItem(kind: .transactions, state: .done(count: 1_280)),
               SetupImportItem(kind: .budgets, state: .done(count: 9)),
               scenario.hasPrefix("setup-import-done-wallet-failed")
                 ? SetupImportItem(kind: .wallet, state: .failed,
                     note: "Your accounts were read, but this test build can’t send Wallet to a server.")
                 : SetupImportItem(kind: .wallet, state: .done(count: 212))]
            : [SetupImportItem(kind: .accounts, state: .done(count: 4)),
               SetupImportItem(kind: .transactions, state: .working),
               SetupImportItem(kind: .budgets, state: .waiting),
               SetupImportItem(kind: .wallet, state: .waiting)] },
          proceed: {}
        )
        .frame(height: scenario.hasSuffix("-short") ? 360 : nil)
      } else if scenario == "plan-setup" {
        TabView {
          Tab("Plan", systemImage: "calendar") {
            PlanView(data: finance, hasSyncAccess: false,
              serverOffer: .subscription(monthlyPrice: "$0.99", trial: "7 days"))
          }
          Tab("Chat", systemImage: "bubble.left.and.bubble.right") { Text("Chat fixture") }
        }
      } else if scenario.hasPrefix("home") || scenario == "plan" || scenario.hasPrefix("more") || receiptStore != nil {
        let accounts = AccountsView(data: finance,
          hasSyncAccess: connection.isConfigured, appleCardConnection: wallet,
          transactionHistoryStoreFactory: factory, localTransactionHistoryStoreFactory: factory)
        TabView(selection: receiptStore != nil ? $receiptTab : .constant(scenario == "plan" ? AppSection.plan : scenario.hasPrefix("more") ? .more : .home)) {
          Tab("Home", systemImage: "house", value: AppSection.home) {
            OverviewView(data: finance, hasSyncAccess: connection.isConfigured, spendingComparison: comparison,
              refreshWalletAccess: {}, notificationManager: FixtureInsightNotifications(),
              transactionHistoryStoreFactory: factory, accounts: accounts)
              .syncStatusAccessory(finance.syncStatus, hiddenKind: .constant(nil),
                retry: { await finance.refresh() }, showDetails: { showsSyncDetails = true })
          }
          if receiptStore != nil {
            Tab("Activity", image: "TabActivity", value: AppSection.activity) {
              ActivityView(storeFactory: factory, accounts: accounts)
            }
          }
          Tab("Plan", systemImage: "calendar", value: AppSection.plan) {
            PlanView(data: finance, hasSyncAccess: connection.isConfigured)
              .syncStatusAccessory(finance.syncStatus, hiddenKind: .constant(nil),
                retry: { await finance.refresh() }, showDetails: { showsSyncDetails = true })
          }
          if receiptStore != nil {
            Tab("Chat", image: "TabChat", value: AppSection.chat) { Text("Chat fixture") }
          }
          Tab("More", image: "TabMore", value: AppSection.more) {
            MoreView(connection: sureConnection, hasSyncAccess: connection.isConfigured, accounts: accounts)
          }
          .badge(receiptStore?.reviewCount ?? 0)
        }
        .modifier(ReceiptMatching(recent: finance.transactions))
        .modifier(ReceiptScanPresentation(
          selection: $receiptTab, automatic: launchDestination == .camera, blocked: { false }
        ))
        .environment(\.settingsServices, receiptStore == nil ? nil : SettingsServices(
          subscriptionAccess: subscriptionAccess, connection: sureConnection,
          analytics: analytics, telemetryBuildDetails: telemetryBuildDetails, diagnostics: FixtureDiagnostics()
        ))
        .environment(\.receiptScanLaunch, receiptStore == nil ? nil : receiptLaunch)
        .environment(\.receiptCamera, receiptCamera)
        .defaultAppStorage(receiptStore == nil ? .standard : receiptPreferences)
        .environment(\.receiptStore, receiptStore)
        .environment(\.transactionEditing, receiptEditing)
        .environment(\.receiptAccountKinds, FixtureActivity.accountKinds)
        .environment(\.receiptActivity, receiptEditing == nil ? nil : ReceiptActivity(connectionID: "fixture") {
          ["receipts-library", "receipts-live"].contains(scenario) ? FixtureActivity.receiptExpenses : FixtureActivity.transactions
        })
        .frame(width: compactFixture ? 390 : nil)
        .overlay(alignment: .bottomLeading) {
          if scenario == "more-resize" {
            Button("Resize more") { compactFixture.toggle() }
          }
        }
        .environment(\.hidesAmounts, receiptStore == nil ? hidesAmounts : scenario == "receipts-private")
        .sheet(isPresented: $showsSyncDetails) {
          SyncStatusSheet(status: finance.syncStatus, retry: { await finance.refresh() }, fix: { _ in })
        }
        .task {
          // Loads once, then loses the server, so the sync capsule shows.
          guard scenario == "home-offline" else { return }
          await finance.refresh()
          client.isOffline = true
          await finance.refresh()
        }
      } else if scenario.hasPrefix("connection-routing") {
        FixtureConnectionRouting(subscriptionAccess: subscriptionAccess, connection: sureConnection,
          hasSyncAccess: scenario == "connection-routing")
      } else if scenario.hasPrefix("sign-in-") {
        Color.clear.sheet(isPresented: .constant(true)) {
          SignInView(subscriptionAccess: subscriptionAccess, connection: sureConnection,
            showConnectionSettings: {})
            .preferredColorScheme(scenario.hasSuffix("dark") ? .dark : .light)
            .task { await subscriptionAccess.refresh() }
        }
      } else if scenario == "developer-debug" {
        NavigationStack {
          DeveloperSettingsView(buildDetails: telemetryBuildDetails)
        }
      } else if scenario.hasPrefix("subscription-") {
        NavigationStack {
          SubscriptionAccessView(access: subscriptionAccess)
        }
        .task { await subscriptionAccess.refresh() }
      } else if scenario.hasPrefix("settings-") {
        NavigationStack {
          ConnectionSettingsView(services: SettingsServices(
            subscriptionAccess: subscriptionAccess, connection: sureConnection,
            analytics: analytics, telemetryBuildDetails: telemetryBuildDetails,
            diagnostics: FixtureDiagnostics()))
        }
          .environment(\.showsDeveloperSettings, true)
          .task { await subscriptionAccess.refresh() }
          .preferredColorScheme(scenario == "settings-paid-dark" ? .dark : .light)
      } else if scenario == "wallet-consent" {
        FixtureFinanceKitSyncScreen(persistConsent: true)
      } else if scenario == "wallet-rejection" {
        FixtureFinanceKitSyncScreen(rejection: .invalidPayload)
      } else if scenario == "wallet-sync" {
        FixtureFinanceKitSyncScreen()
      } else {
        TabView {
          Tab("Accounts", systemImage: "building.columns") {
            NavigationStack {
              AccountsView(data: finance,
                hasSyncAccess: connection.isConfigured, appleCardConnection: wallet,
                transactionHistoryStoreFactory: factory, localTransactionHistoryStoreFactory: factory,
                bankConnections: bankConnections)
            }
          }
          Tab("Spending", systemImage: "chart.xyaxis.line") {
            ScrollView { SpendingComparisonCard(store: comparison).padding() }
              .task { if connection.allowsWalletPreview { await wallet.refresh() } }
          }
        }
      }
    }
  }
}

private struct FixtureAssistantTabs: View {
  var connection: SureConnection
  @State private var selection: AppSection = .chat

  var body: some View {
    TabView(selection: $selection) {
      Tab("Overview", systemImage: "rectangle.grid.2x2.fill", value: .home) {
        Text("Overview fixture")
      }
      Tab("Assistant", systemImage: "sparkles", value: .chat) {
        AssistantView(connection: connection, remoteAssistant: FixtureRemoteAssistant(), localAssistant: FixtureLocalAssistant(),
          localHistory: FixtureAssistantHistory(), makeMessageID: { UUID() }, now: { FixtureClient.date })
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .modifier(TabSwipeNavigationModifier { selection = $0 > 0 ? .chat : .home })
  }
}

private struct FixtureInsightTabs: View {
  var finance: FinanceDataStore
  var client: FixtureClient
  @State private var selection: AppSection = .home

  var body: some View {
    TabView(selection: $selection) {
      Tab("Overview", systemImage: "rectangle.grid.2x2.fill", value: .home) {
        ScrollView {
          VStack {
            Text("Overview swipe area")
              .frame(maxWidth: .infinity, minHeight: 100)
              .contentShape(Rectangle())
              .accessibilityIdentifier("tab-swipe-area")
            InsightCard(insights: finance.insights, isLoading: finance.isLoadingInsights,
              errorMessage: finance.insightError, notificationManager: FixtureInsightNotifications(),
              acknowledgingIDs: finance.acknowledgingInsightIDs,
              acknowledgmentError: finance.insightAcknowledgmentError,
              acknowledge: { insight in Task { await finance.acknowledgeInsight(insight) } })
            if client.insightDismissalPending {
              Button("Finish insight dismissal") { client.finishInsightDismissal() }
            }
            Color.clear.frame(height: 700)
            Text("End of overview")
          }
          .padding()
        }
      }
      Tab("Assistant", systemImage: "sparkles", value: .chat) {
        Text("Assistant fixture").frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .modifier(TabSwipeNavigationModifier { selection = $0 > 0 ? .chat : .home })
  }
}

private struct FixtureConnectionRouting: View {
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  var hasSyncAccess: Bool
  @State private var presentation: ConnectionPresentation?

  var body: some View {
    FixtureConnectionPrompt(hasSyncAccess: hasSyncAccess)
      .modifier(ConnectionPresentationModifier(presentation: $presentation,
        subscriptionAccess: subscriptionAccess, connection: connection))
      .task { await subscriptionAccess.refresh() }
  }
}

private struct FixtureConnectionPrompt: View {
  @Environment(\.showConnectionSettings) private var showSettings
  var hasSyncAccess: Bool

  var body: some View {
    NavigationStack {
      SureConnectionPrompt(hasSyncAccess: hasSyncAccess)
        .toolbar {
          ToolbarItem(placement: .primaryAction) {
            Button("Settings", systemImage: "gearshape") { showSettings() }
              .labelStyle(.iconOnly)
          }
        }
    }
  }
}

@MainActor
private final class FixtureAnalyticsPreferences: AnalyticsPreferences {
  var analyticsEnabled = true
}

@MainActor
private final class FixtureAnalyticsClient: AnalyticsClient {
  func start() {}
  func stop() {}
  func capture(_ event: UsageEvent) {}
  func resetIdentity() {}
}

@MainActor
struct FixtureSubscriptionService: SubscriptionServicing {
  var isEntitled = false
  var offersChoice = false
  func plans() async throws -> [SubscriptionPlan] {
    if offersChoice {
      return [
        SubscriptionPlan(id: "annual", price: "$9.99", isAnnual: true, trialDuration: "7 days",
          title: "Yearly", billingPeriod: "1 year", monthlyEquivalent: "$0.83", savingsPercent: 16,
          familyShareable: true),
        SubscriptionPlan(id: "monthly", price: "$0.99", isAnnual: false, trialDuration: "7 days",
          title: "Monthly", billingPeriod: "1 month", familyShareable: true)
      ]
    }
    return [SubscriptionPlan(id: "monthly", price: "$0.99", isAnnual: false,
      title: "Monthly", billingPeriod: "1 month")]
  }
  func entitlement() async -> SubscriptionEntitlement? {
    isEntitled ? SubscriptionEntitlement(expiration: Date(timeIntervalSince1970: 86_400), renewalCancelled: false) : nil
  }
  func purchase(_ id: String) async throws -> SubscriptionPurchaseOutcome { .cancelled }
  func restore() async throws {}
  func observe(_ changed: @escaping @MainActor () async -> Void) async {}
}

@MainActor
private final class FixtureDiagnostics: DiagnosticsControlling {
  var isEnabled = true
  var isAvailable: Bool { true }
  func setEnabled(_ enabled: Bool) { isEnabled = enabled }
  func log(_ record: DiagnosticRecord) {}
}

@MainActor
@Observable
private final class FixtureAuthentication: ConnectionAuthenticating {
  private(set) var status: ConnectionStatus = .notConnected
  var pendingOnboarding: MobileSSOOnboardingContext? { nil }
  var isConfigured: Bool { serverURL != nil }
  var isSignedOut: Bool { !isConfigured }
  private(set) var generation = 0
  private(set) var canLogOut: Bool
  var requiresSecondFactor: Bool
  private(set) var serverURL: URL?
  init(canLogOut: Bool = false, requiresSecondFactor: Bool = false, connected: Bool = false) {
    self.canLogOut = canLogOut
    self.requiresSecondFactor = requiresSecondFactor
    serverURL = connected ? SureDemoServer.baseURL : nil
  }
  var allowsWalletPreview: Bool { false }
  var connectionID: String? { isConfigured ? "ui-test-fixture" : nil }
  var isOAuthConnected: Bool { false }
  func matchesStoredAPIKey(_ key: String) -> Bool { false }
  func signIn(_ method: AuthenticationMethod, serverURL: String) async {
    switch method {
    case .provider(.google): status = .failed("Google sign-in started in the test fixture.")
    case .provider(.apple): status = .failed("Apple sign-in started in the test fixture.")
    case .passkey: status = .failed("Passkey sign-in started in the test fixture.")
    case .password(_, _, let code):
      guard requiresSecondFactor else { status = .connecting; return }
      guard code == "123456" else { status = .requiresSecondFactor; return }
      self.serverURL = try? OAuthServerURL(serverURL).url
      if isConfigured { generation += 1 }
      status = isConfigured ? .connected : .notConnected
    default: break
    }
  }
  func cancel() { status = .notConnected }
  func cancelOnboarding() {}
  func logOut() async { canLogOut = false; serverURL = nil; status = .notConnected }
}

@MainActor
private final class FixtureConnection: ConnectionStateProviding {
  var isConfigured: Bool { !allowsWalletPreview }
  var sessionGeneration = 0
  let allowsWalletPreview: Bool
  init(preview: Bool) { allowsWalletPreview = preview }
}

private struct FixtureWallet: AppleCardConnecting {
  var isAvailable = true
  func authorizationStatus() async throws -> AppleCardAuthorization { .authorized }
  func requestAuthorization() async throws -> AppleCardAuthorization { .authorized }
  func fetchAccounts() async throws -> [LocalFinancialAccount] {
    [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: "Apple Card Preview",
      institutionName: "Wallet", kind: .liability, balance: Money(minorUnits: 12500, currency: CurrencyCode("USD")!))]
  }
}

@MainActor
@Observable
private final class FixtureClient: FinanceDataClient, TransactionHistoryClient, SpendingComparisonClient, WalletSpendingComparisonProviding, CashFlowProviding {
  static let date = ISO8601DateFormatter().date(from: "2024-02-15T12:00:00Z")!
  private var failFirst: Bool
  private var syncedWallet: Bool
  init(failFirst: Bool, syncedWallet: Bool = false) { self.failFirst = failFirst; self.syncedWallet = syncedWallet }
  /// Every read after this fails as if Sure were unreachable.
  var isOffline = false
  /// The accounts `FixtureBankConnections` feeds, plus one entered by hand.
  var showsLinkedAccounts = false
  var layoutScenario = ""
  var holdReads = false
  private func waitForRead() async throws {
    guard holdReads else { return }
    for await _ in AsyncStream<Void>(bufferingPolicy: .unbounded, { _ in }) {}
    try Task.checkCancellation()
  }

  func fetchAccounts() async throws -> [FinanceAccount] {
    try await waitForRead()
    if layoutScenario == "more-empty" { return [] }
    if isOffline { throw DataFailure.offline }
    if showsLinkedAccounts { return FixtureBankConnections.accounts }
    if syncedWallet {
      return [.init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!, name: "Synchronized Apple Card",
        institution: "Institution unavailable", kind: .credit,
        balance: Money(minorUnits: 12500, currency: CurrencyCode("USD")!), tintName: "orange", isLiability: true,
        walletSourceAccountID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!),
        .init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000003")!, name: "Apple Card (Monthly)",
          institution: "Aggregator", kind: .credit, balance: Money(minorUnits: 9900, currency: CurrencyCode("USD")!), tintName: "orange")]
    }
    return [.init(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, name: "Sure Checking",
      institution: "Sure", kind: .cash, balance: Money(minorUnits: 50000, currency: CurrencyCode("USD")!), tintName: "blue")]
  }
  /// Home and Plan with every block filled in.
  var showsFinances = false
  var downloadedBalance = false
  var unavailableBalance = false
  func readMetadata(for key: String) async -> ReadMetadata? {
    guard downloadedBalance, key == "balance-sheet" else { return nil }
    return ReadMetadata(fetchedAt: Self.date, source: .cache)
  }
  func fetchBalanceSheet() async throws -> BalanceSheetRecord {
    try await waitForRead()
    guard showsFinances, !unavailableBalance else { throw DataFailure.unavailable }
    if isOffline { throw DataFailure.offline }
    return FixtureFinances.balanceSheet
  }
  func fetchTransactions(in dateWindow: TransactionDateWindow) async throws -> [FinanceTransaction] {
    try await waitForRead()
    guard showsFinances, layoutScenario != "home-empty" else { return [] }
    if layoutScenario == "home-full" || layoutScenario == "home-wrapped" {
      return FixtureActivity.purchases(wrapped: layoutScenario == "home-wrapped")
    }
    if layoutScenario == "home-short" { return Array(FixtureActivity.transactions.prefix(4)) }
    let purchases = layoutScenario == "home-large" ? [FixtureActivity.largePurchase] : []
    return purchases + FixtureActivity.transactions.filter { dateWindow.contains($0.date) }
  }
  nonisolated func fetchSummary(for month: SpendingMonth) async throws -> CashFlow {
    try await FixtureFinances.summary(for: month, comparison: fetchComparison(for: month))
  }
  var showsActivity = false
  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    try await waitForRead()
    if layoutScenario == "home-full" || layoutScenario == "home-wrapped" {
      return FixtureActivity.purchases(wrapped: layoutScenario == "home-wrapped")
    }
    return showsActivity ? FixtureActivity.transactions : []
  }
  func fetchBudgetCategories() async throws -> [BudgetCategory] {
    try await waitForRead()
    return showsFinances ? FixtureFinances.budget : []
  }
  var showInsights = false
  var insightDismissalFailure = false
  var holdsInsightDismissal = false
  var insightDismissalPending = false
  @ObservationIgnored private var insightDismissalContinuation: CheckedContinuation<Void, Never>?

  func finishInsightDismissal() {
    insightDismissalPending = false
    let continuation = insightDismissalContinuation
    insightDismissalContinuation = nil
    continuation?.resume()
  }
  var acknowledgedInsights: Set<UUID> = []
  func fetchInsights() async throws -> [BackendInsight] {
    try await waitForRead()
    guard showInsights, layoutScenario != "home-empty" else { return [] }
    var items = [
      BackendInsight(id: "00000000-0000-4000-8000-000000000601", type: "idle_cash",
        title: "Put idle cash to work", body: "Review your cash allocation.", priority: "medium", status: "active"),
      BackendInsight(id: "00000000-0000-4000-8000-000000000602", type: "budget_on_track",
        title: "Your budget is on track", body: "Spending is within your plan.", priority: "low", status: "active")
    ]
    if layoutScenario == "home-one" { items.removeLast() }
    if layoutScenario == "home-five" {
      for index in 3...5 {
        items.append(BackendInsight(id: "00000000-0000-4000-8000-00000000060\(index)", type: "idle_cash",
          title: "Savings reminder \(index)", body: "Review your accounts before the end of the month.",
          priority: "low", status: "active"))
      }
    }
    return items.filter { !acknowledgedInsights.contains(UUID(uuidString: $0.id)!) }
  }
  func acknowledgeInsight(id: UUID, requiredServerURL: URL?) async throws {
    if holdsInsightDismissal {
      await withCheckedContinuation { continuation in
        insightDismissalContinuation = continuation
        insightDismissalPending = true
      }
    }
    if insightDismissalFailure { throw SureAPIError.server(500) }
    acknowledgedInsights.insert(id)
  }
  func fetchComparison(for month: SpendingMonth, access: WalletSpendingAccess) async throws -> SpendingComparison {
    try await fetchComparison(for: month)
  }
  func fetchComparison(for month: SpendingMonth) async throws -> SpendingComparison {
    if failFirst { failFirst = false; throw DataFailure.offline }
    let asOf = try LocalDate(year: 2024, month: 2, day: 15)
    let previous = month.shifted(by: -1)
    return try SpendingComparison(month: month, asOf: asOf, currency: CurrencyCode("USD")!,
      current: (1...(month == SpendingMonth(containing: asOf) ? 15 : month.dayCount)).map { .init(date: try month.date(day: $0), amount: Decimal($0 * 10)) },
      previous: (1...previous.dayCount).map { .init(date: try previous.date(day: $0), amount: Decimal($0 * 12)) })
  }
}

struct FixtureInsightNotifications: InsightNotificationControlling {
  func enableInsightNotifications() async -> Bool { false }
  func disableInsightNotifications() async {}
}

/// Setup from a chosen step, with every answer fixed. The store is state, so
/// moving between steps survives a redraw.
private struct FixtureSetup: View {
  var subscriptionAccess: SubscriptionAccessStore
  var connection: SureConnection
  @State private var store: SetupStore

  init(step: String, subscriptionAccess: SubscriptionAccessStore, connection: SureConnection) {
    self.subscriptionAccess = subscriptionAccess
    self.connection = connection
    let steps: [String: SetupStore.Step] = [
      "subscribe": .subscribe, "server": .server, "sign-in": .signIn, "code": .secondFactor,
      "wallet": .wallet, "wallet-check": .walletCheck, "alerts": .notifications
    ]
    // "server-gateway" and "server-moved" answer the server check as a
    // forward-auth proxy in front of Sure would.
    let failure: ServerCheckFailure? = ["server-gateway": .signInGateway, "server-moved": .movedAddress][step]
    _store = State(initialValue: SetupStore(path: .server, environment: .init(
      hasAccess: { step != "subscribe" }, isSignedIn: { false },
      checkServer: { _ in
        if let failure {
          return ServerCheck(providers: nil, report: ServerCheckReport(
            failure: failure, httpStatus: 302, attempts: 1, duration: .zero))
        }
        return ServerCheck(
          providers: [SSOProvider(rawValue: "authentik", label: "Sign in with Authentik", strategy: "openid_connect")],
          report: ServerCheckReport(attempts: 1, duration: .zero)
        )
      },
      walletCanBeAsked: { true },
      walletAccounts: { ["Apple Card", "Apple Cash", "Savings"] },
      connectWallet: { true }, allowNotifications: { true }, signInToDemo: { true },
      runImport: { _, _ in try? await Task.sleep(for: .seconds(2)) },
      counts: { .init(accounts: 4, transactions: 86, budgets: 9, wallet: 2) }
    ), startingAt: steps[step] ?? .server))
  }

  var body: some View {
    SetupView(store: store, subscriptionAccess: subscriptionAccess, connection: connection,
      close: {}, finish: {})
      .task { await subscriptionAccess.refresh() }
  }
}
