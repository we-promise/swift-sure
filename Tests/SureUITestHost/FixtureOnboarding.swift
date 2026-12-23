import Observation
import SureKit
import SwiftUI

/// An offline run through the app's screens. The menu changes only the fixtures.
struct FixtureOnboarding: View {
  let finance: FinanceDataStore
  let comparison: SpendingComparisonStore
  let factory: TransactionHistoryStoreFactory
  let wallet: AppleCardConnectionStore
  @State private var session = FixtureSetupSession()
  @State private var setup: SetupStore?
  @State private var demo = false
  @State private var showsLegalNote = false

  var body: some View {
    Group {
      if session.firstRun.isClosed {
        home
      } else {
        OnboardingCover(firstRun: session.firstRun, setup: setup, access: session.access,
          connection: session.connection, showsWalletChoice: false, close: close, finish: finish)
          .onChange(of: session.firstRun.outcome) { _, outcome in
            guard let outcome, setup == nil else { return }
            start(outcome == .exploreDemo ? .demo : .server)
          }
          .onChange(of: session.connection.requiresSecondFactor) { _, required in
            if required { session.connection.secondFactorCode = "134826" }
          }
          .onChange(of: setup?.step) { old, new in
            if old == .secondFactor, new == .signIn { session.seed() }
          }
          .overlay(alignment: .topTrailing) { menu }
      }
    }
    .task(id: ObjectIdentifier(session)) { await session.access.refresh() }
    .environment(\.openURL, OpenURLAction { _ in showsLegalNote = true; return .handled })
    .alert("Offline preview", isPresented: $showsLegalNote) {
      Button("OK") {}
    } message: {
      Text("This build uses sample data. Purchases, permissions and sign-in are simulated.")
    }
  }

  private var home: some View {
    let accounts = AccountsView(data: finance, hasSyncAccess: true, appleCardConnection: wallet,
      transactionHistoryStoreFactory: factory, localTransactionHistoryStoreFactory: factory)
    return VStack(spacing: 0) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) { sampleControls }
        VStack(spacing: 4) { sampleControls }
      }
      .font(SureTheme.smallStrong)
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity, minHeight: 44)
      TabView {
        Tab("Home", systemImage: "house") {
          OverviewView(data: finance, hasSyncAccess: true, spendingComparison: comparison,
            refreshWalletAccess: {}, notificationManager: FixtureInsightNotifications(),
            transactionHistoryStoreFactory: factory, accounts: accounts)
        }
        Tab("Activity", systemImage: "arrow.left.arrow.right") {
          ActivityView(storeFactory: factory, accounts: accounts)
        }
        Tab("Plan", systemImage: "calendar") { PlanView(data: finance, hasSyncAccess: true) }
      }
    }
  }

  @ViewBuilder private var sampleControls: some View {
    Text(demo ? "Demo data" : "Sample data")
    if demo { Button("Connect my server") { reset(); start(.server) } }
    Button("Replay welcome") { reset() }
  }

  private func start(_ path: SetupStore.Path) {
    demo = path == .demo
    setup = session.makeSetup(path, finance: finance)
  }

  private func close() {
    session.connection.cancelAuthentication()
    setup?.close()
    setup = nil
    session.firstRun.reopen()
    session.firstRun.showChoices()
  }

  private func finish() {
    session.firstRun.close()
    setup = nil
  }

  private func reset() {
    setup?.close()
    setup = nil
    session = FixtureSetupSession()
    demo = false
  }

  private var menu: some View {
    Menu {
      Text("Sure Hero · Offline sample data")
      Button("Replay welcome") { reset() }
      Button("Server or demo") { reset(); session.firstRun.showChoices() }
      Button("Reset sample fields") { session.seed() }
      Menu("Sign-in options") {
        ForEach(FixtureSetupSession.Provider.allCases, id: \.self) { provider in
          Button(provider.rawValue) {
            reset()
            session.provider = provider
            let current = session
            Task {
              await current.activate()
              guard current === session else { return }
              start(.server)
              await setup?.submitServer(current.connection.serverURL)
            }
          }
        }
      }
      Button("Preview a Wallet sync failure") {
        reset()
        let current = session
        Task {
          await current.activate()
          guard current === session else { return }
          current.failWallet = true
          start(.server)
          guard let setup else { return }
          await setup.submitServer(current.connection.serverURL)
          setup.signedIn()
          await setup.allowWallet()
          if let account = setup.walletReview?.accounts.first { setup.shareWallet([account.id]) }
          setup.skipNotifications()
        }
      }
    } label: {
      Image(systemName: "slider.horizontal.3")
        .frame(width: 44, height: 44).background(.thinMaterial, in: Circle())
    }
    .accessibilityLabel("Preview options")
    .padding(.trailing, 16).padding(.top, 8)
  }
}

@MainActor
@Observable
private final class FixtureSetupSession {
  enum Provider: String, CaseIterable {
    case authentik = "Authentik", google = "Google", several = "Multiple", none = "No SSO"
    var list: [SSOProvider] {
      let authentik = SSOProvider(rawValue: "authentik", label: "Sign in with Authentik", strategy: "openid_connect")
      switch self {
      case .authentik: return [authentik]
      case .google: return [.google]
      case .several: return [authentik, .google]
      case .none: return []
      }
    }
  }

  let access: SubscriptionAccessStore
  let connection: SureConnection
  let firstRun: FirstRunStore
  var provider = Provider.authentik
  var failWallet = false

  init() {
    let access = SubscriptionAccessStore(service: SmokePurchases(),
      gate: BackendAccessGate(now: { .distantPast }), waitUntil: { _ in throw CancellationError() })
    self.access = access
    connection = SureConnection(initialState: .init(serverURL: "", credentials: .init(session: nil),
      isExplicitlySignedOut: true, requestContext: nil, initializationError: nil), authentication: SmokeAuthentication())
    firstRun = FirstRunStore(configuration: .init(region: .unitedStates, currentMonth: "December", previousMonth: "November"),
      walletAvailable: true, walletComingSoon: true,
      serverOffer: { .resolve(hasAccess: access.hasAccess, plans: access.plans) },
      connectWallet: { false }, markCompleted: {})
    seed()
  }

  func seed() {
    connection.serverURL = "https://sure.example.com"
    connection.email = "alex@example.com"
    connection.password = String(UUID().uuidString.prefix(8)) + "!aB3"
    connection.apiKey = UUID().uuidString
    connection.firstName = "Alex"
    connection.lastName = "Morgan"
    connection.inviteCode = "EXAMPLE"
    if connection.requiresSecondFactor { connection.secondFactorCode = "134826" }
  }

  func activate() async { await access.restore() }

  func makeSetup(_ path: SetupStore.Path, finance: FinanceDataStore) -> SetupStore {
    let accounts = ["Apple Card", "Apple Cash", "Savings"].enumerated().map { index, name in
      LocalFinancialAccount(id: UUID(uuidString: "00000000-0000-4000-8000-00000000000\(index)")!,
        name: name, institutionName: "Apple Wallet", kind: index == 0 ? .liability : .asset,
        balance: Money(minorUnits: 2500, currency: CurrencyCode("USD")!))
    }
    var selected: [String] = path == .wallet ? accounts.map(\.name) : []
    return SetupStore(path: path, environment: .init(
      hasAccess: { self.access.hasAccess }, isSignedIn: { self.connection.status == .connected },
      checkServer: { address in
        let valid = (try? OAuthServerURL(address)) != nil
        return ServerCheck(providers: valid ? self.provider.list : nil,
          report: .init(failure: valid ? nil : .invalidAddress, attempts: 1, duration: .zero))
      },
      walletCanBeAsked: { true }, walletAccess: { .allowed }, walletAccounts: { selected }, connectWallet: { true },
      reviewWallet: {
        WalletSharingReview(serverURL: URL(string: "https://sure.example.com")!,
          connectionID: "fixture", accounts: accounts)
      },
      approveWallet: { review, selection in
        guard let chosen = review.selection(selection, from: accounts) else { return false }
        selected = chosen.map(\.name)
        return true
      },
      allowNotifications: { true }, signInToDemo: { true },
      runImport: { _, _ in await finance.refresh() },
      counts: {
        .init(accounts: finance.accounts.count, transactions: FixtureActivity.transactions.count,
          budgets: finance.budgets.count, wallet: selected.count,
          failed: self.failWallet ? [.wallet] : [], notes: [.wallet: "The server didn’t respond."],
          canRetryWallet: self.failWallet)
      },
      retryWalletSync: { self.failWallet = false }
    ))
  }
}

@MainActor
private final class SmokePurchases: SubscriptionServicing {
  private var active = false
  func plans() async throws -> [SubscriptionPlan] { try await FixtureSubscriptionService(offersChoice: true).plans() }
  func entitlement() async -> SubscriptionEntitlement? {
    active ? .init(expiration: .distantFuture, renewalCancelled: false) : nil
  }
  func purchase(_ id: String) async throws -> SubscriptionPurchaseOutcome { active = true; return .completed }
  func restore() async throws { active = true }
  func observe(_ changed: @escaping @MainActor () async -> Void) async {}
}

@MainActor
@Observable
private final class SmokeAuthentication: ConnectionAuthenticating {
  private(set) var status: ConnectionStatus = .notConnected
  var isConfigured: Bool { status == .connected }
  var isSignedOut: Bool { !isConfigured }
  var pendingOnboarding: MobileSSOOnboardingContext? { nil }
  private(set) var generation = 0
  var canLogOut: Bool { isConfigured }
  var allowsWalletPreview: Bool { false }
  var connectionID: String? { isConfigured ? "sample" : nil }
  private(set) var serverURL: URL?
  var isOAuthConnected: Bool { false }
  func matchesStoredAPIKey(_ key: String) -> Bool { false }
  func signIn(_ method: AuthenticationMethod, serverURL: String) async {
    if case .password(_, _, nil) = method { status = .requiresSecondFactor; return }
    self.serverURL = URL(string: serverURL)
    generation += 1
    status = .connected
  }
  func cancel() { status = .notConnected }
  func cancelOnboarding() {}
  func logOut() async { cancel() }
}
