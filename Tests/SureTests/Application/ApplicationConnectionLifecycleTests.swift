import Foundation
import Testing
@testable import Sure

@MainActor
@Suite("Application connection lifecycle")
struct ApplicationConnectionLifecycleTests {
  private let domain = "sure-lifecycle-\(UUID().uuidString)"

  private func connection(defaults: UserDefaults, credentials: LifecycleCredentialRepository,
                          lifecycle: ApplicationConnectionLifecycle) -> SureConnection {
    let preferences = UserDefaultsConnectionPreferences(defaults: defaults)
    let state = SureConnectionInitialState.load(credentials: credentials, preferences: preferences)
    return SureConnection(initialState: state, session: SureSession(context: state.requestContext),
      credentials: credentials, preferences: preferences, oauth: LifecycleOAuthStub(),
      mobileSSO: UnavailableMobileSSOAuthenticator(), verify: { _ in }, beginCredentialChange: {},
      endCredentialChange: {}, lifecycle: lifecycle, accessGate: entitledTestGate())
  }

  private func credentials() throws -> LifecycleCredentialRepository {
    let session = try StoredAPIKeySession(serverURL: #require(URL(string: "https://sure.example")),
      apiKey: "fixture", isVerified: true)
    return LifecycleCredentialRepository(snapshot: .init(session: .apiKey(session)))
  }

  @Test("Logout and account deletion keep each privacy choice on the next launch",
    arguments: [true, false], [true, false])
  func privacyChoices(usage: Bool, crashes: Bool) async throws {
    for deleting in [false, true] {
      let defaults = try #require(UserDefaults(suiteName: domain))
      defer { defaults.removePersistentDomain(forName: domain) }
      let lifecycle = ApplicationConnectionLifecycle()
      let stored = try credentials()
      let current = connection(defaults: defaults, credentials: stored, lifecycle: lifecycle)
      let usageClient = CollectionRecorder()
      let crashClient = CollectionRecorder()
      let analytics = AnalyticsStore(preferences: UserDefaultsAnalyticsPreferences(defaults: defaults), client: usageClient)
      let diagnostics = DiagnosticsStore(preferences: UserDefaultsDiagnosticsPreferences(defaults: defaults), client: crashClient)
      #expect(analytics.isEnabled && diagnostics.isEnabled)
      analytics.setEnabled(usage)
      diagnostics.setEnabled(crashes)
      lifecycle.analytics = analytics
      lifecycle.diagnostics = diagnostics
      lifecycle.resetAppData = {
        try ApplicationDataResetter(defaults: defaults, domain: domain,
          appSupportDirectory: URL.temporaryDirectory.appendingPathComponent(domain), clearSecrets: {}).reset()
      }
      await lifecycle.didCommitConnectionChange()
      #expect(UserDefaultsAnalyticsPreferences(defaults: defaults).analyticsEnabled == usage)
      #expect(UserDefaultsDiagnosticsPreferences(defaults: defaults).diagnosticsEnabled == crashes)
      defaults.set(true, forKey: "sureFirstRunCompleted")
      defaults.set("https://sure.example", forKey: "sureServerURL")
      if deleting {
        let client = AccountManagementClientFake()
        await AccountManagementStore(client: client, signOut: { await current.logOut() }).deleteAccount()
        #expect(client.calls == ["deleteAccount"])
      } else {
        await current.logOut()
      }
      #expect(current.isSignedOut && !current.isConfigured)
      #expect(try stored.loadCredentials().session == nil)
      #expect(usageClient.resets == (usage ? 2 : 0))

      let reopened = try #require(UserDefaults(suiteName: domain))
      #expect(reopened.object(forKey: "sureFirstRunCompleted") == nil)
      #expect(UserDefaultsConnectionPreferences(defaults: reopened).serverURL() == nil)
      let newUsageClient = CollectionRecorder()
      let newCrashClient = CollectionRecorder()
      AnalyticsStore(preferences: UserDefaultsAnalyticsPreferences(defaults: reopened),
        client: newUsageClient).capture(.appOpened)
      DiagnosticsStore(preferences: UserDefaultsDiagnosticsPreferences(defaults: reopened),
        client: newCrashClient).log(.launched)
      #expect(newUsageClient.starts == (usage ? 1 : 0))
      #expect(newUsageClient.events == (usage ? 1 : 0))
      #expect(newCrashClient.starts == (crashes ? 1 : 0))
      #expect(newCrashClient.events == (crashes ? 1 : 0))
    }
  }

  @Test("A failed cleanup stays signed out and can be retried after launch",
    arguments: [true, false])
  func cleanupRetry(credentialRemains: Bool) async throws {
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    var analytics = UserDefaultsAnalyticsPreferences(defaults: defaults)
    analytics.analyticsEnabled = false
    var diagnostics = UserDefaultsDiagnosticsPreferences(defaults: defaults)
    diagnostics.diagnosticsEnabled = false
    let stored = try credentials()
    let lifecycle = ApplicationConnectionLifecycle()
    let current = connection(defaults: defaults, credentials: stored, lifecycle: lifecycle)
    let directory = URL.temporaryDirectory.appendingPathComponent(domain)
    var reset = ApplicationDataResetter(defaults: defaults, domain: domain, appSupportDirectory: directory,
      clearSecrets: { throw DataFailure.cleanup })
    lifecycle.resetAppData = { try reset.reset() }
    stored.failNextReplace = credentialRemains
    await current.logOut()
    #expect(current.status == .failed(DataFailure.cleanup.localizedDescription))
    #expect(current.isSignedOut && current.canLogOut)
    #expect((try stored.loadCredentials().session != nil) == credentialRemains)
    let reopened = try #require(UserDefaults(suiteName: domain))
    let recovery = ApplicationConnectionLifecycle()
    let retry = connection(defaults: reopened, credentials: stored, lifecycle: recovery)
    #expect(retry.isSignedOut && !retry.isConfigured)
    #expect(retry.apiKey.isEmpty && retry.canLogOut)
    #expect(!UserDefaultsAnalyticsPreferences(defaults: reopened).analyticsEnabled)
    #expect(!UserDefaultsDiagnosticsPreferences(defaults: reopened).diagnosticsEnabled)
    reset.clearSecrets = {}
    recovery.resetAppData = { try reset.reset() }
    await retry.logOut()
    #expect(retry.status == .notConnected)
    #expect(try stored.loadCredentials().session == nil)
    let clean = connection(defaults: reopened, credentials: stored, lifecycle: ApplicationConnectionLifecycle())
    #expect(clean.isSignedOut && !clean.isConfigured && !clean.canLogOut)
    #expect(!UserDefaultsAnalyticsPreferences(defaults: reopened).analyticsEnabled)
    #expect(!UserDefaultsDiagnosticsPreferences(defaults: reopened).diagnosticsEnabled)
    clean.serverURL = "https://new.sure.example"
    clean.apiKey = "fixture"
    await clean.connectWithAPIKey()
    #expect(clean.isConfigured && !clean.isSignedOut)
    #expect(!UserDefaultsConnectionPreferences(defaults: reopened).isExplicitlySignedOut())
    #expect(!UserDefaultsAnalyticsPreferences(defaults: reopened).analyticsEnabled)
    #expect(!UserDefaultsDiagnosticsPreferences(defaults: reopened).diagnosticsEnabled)
  }

  @Test("A verified API-key connection loads every shared finance resource")
  func apiKeyConnectionLoadsFinanceData() async throws {
    let serverURL = try #require(URL(string: "https://sure.example"))
    let credentials = LifecycleCredentialRepository()
    let preferences = LifecycleConnectionPreferences(serverURL: serverURL.absoluteString)
    let session = SureSession(context: nil)
    let lifecycle = ApplicationConnectionLifecycle()
    var resetCount = 0
    lifecycle.resetAppData = { resetCount += 1 }
    var offlineClearCount = 0
    lifecycle.clearOfflineResponses = { offlineClearCount += 1 }
    let connection = SureConnection(
      initialState: SureConnectionInitialState(
        serverURL: serverURL.absoluteString,
        credentials: StoredCredentialSnapshot(session: nil),
        isExplicitlySignedOut: false,
        requestContext: nil,
        initializationError: nil
      ),
      session: session,
      credentials: credentials,
      preferences: preferences,
      oauth: LifecycleOAuthStub(),
      mobileSSO: UnavailableMobileSSOAuthenticator(),
      verify: { context in
        #expect(context.baseURL == serverURL)
        #expect(context.authorization == .apiKey("valid-key"))
      },
      beginCredentialChange: { },
      endCredentialChange: { },
      lifecycle: lifecycle,
      accessGate: entitledTestGate()
    )
    let expectedContext = try SureRequestContext(
      baseURL: serverURL,
      authorization: .apiKey("valid-key")
    )
    let client = LifecycleFinanceDataClient(
      session: session,
      expectedContext: expectedContext
    )
    let financeData = FinanceDataStore(
      connection: connection,
      client: client,
      calendar: Calendar(identifier: .gregorian),
      now: { Date(timeIntervalSince1970: 1_800_000_000) },
      syncInsights: { _ in }
    )
    let notifications = LifecycleNotificationSpy()
    lifecycle.financeData = financeData
    lifecycle.notificationLifecycle = notifications
    connection.apiKey = "valid-key"

    await connection.connectWithAPIKey()

    #expect(offlineClearCount == 1)
    #expect(connection.status == .connected)
    #expect(financeData.state == .loaded)
    #expect(financeData.balanceSheet != nil)
    #expect(financeData.accounts.map(\.id) == [lifecycleID(1)])
    #expect(financeData.transactions.map(\.id) == [lifecycleID(2)])
    #expect(financeData.budgets.map(\.id) == [lifecycleID(3)])
    #expect(financeData.insights.map(\.id) == ["insight-1"])
    let calls = await client.recordedCalls()
    #expect(calls.count == LifecycleFinanceCall.allCases.count)
    for call in LifecycleFinanceCall.allCases {
      #expect(calls.filter { $0 == call }.count == 1)
    }
    #expect(notifications.didConnectCount == 1)

    await connection.logOut()

    #expect(offlineClearCount == 2)
    #expect(resetCount == 1)
    #expect(financeData.insights.isEmpty)
    #expect(financeData.accounts.isEmpty)
    #expect(financeData.transactions.isEmpty)
    #expect(financeData.budgets.isEmpty)
    #expect(financeData.balanceSheet == nil)
    #expect(!connection.isConfigured)
    #expect(connection.email.isEmpty)
    #expect(connection.password.isEmpty)
  }

  @Test("Cancellation after cleanup restores the prior session data")
  func cancelledAPIKeyChangeRestoresFinanceData() async throws {
    let oldSession = try StoredAPIKeySession(
      serverURL: #require(URL(string: "https://old.sure.example")),
      apiKey: "old-key",
      isVerified: true
    )
    let oldContext = try oldSession.requestContext()
    let snapshot = StoredCredentialSnapshot(session: .apiKey(oldSession))
    let credentials = LifecycleCredentialRepository(snapshot: snapshot)
    let preferences = LifecycleConnectionPreferences(
      serverURL: oldSession.serverURL.absoluteString
    )
    let session = SureSession(context: oldContext)
    let lifecycle = ApplicationConnectionLifecycle()
    var offlineClearCount = 0
    lifecycle.clearOfflineResponses = { offlineClearCount += 1 }
    let gate = LifecycleCredentialChangeGate()
    let connection = SureConnection(
      initialState: SureConnectionInitialState(
        serverURL: oldSession.serverURL.absoluteString,
        credentials: snapshot,
        isExplicitlySignedOut: false,
        requestContext: oldContext,
        initializationError: nil
      ),
      session: session,
      credentials: credentials,
      preferences: preferences,
      oauth: LifecycleOAuthStub(),
      mobileSSO: UnavailableMobileSSOAuthenticator(),
      verify: { _ in },
      beginCredentialChange: { await gate.begin() },
      endCredentialChange: { gate.end() },
      lifecycle: lifecycle,
      accessGate: entitledTestGate()
    )
    let client = LifecycleFinanceDataClient(
      session: session,
      expectedContext: oldContext
    )
    let financeData = makeFinanceData(connection: connection, client: client)
    let notifications = LifecycleNotificationSpy()
    lifecycle.financeData = financeData
    lifecycle.notificationLifecycle = notifications
    connection.serverURL = "https://new.sure.example"
    connection.apiKey = "candidate-key"

    let connectionTask = Task { @MainActor in
      await connection.connectWithAPIKey()
    }
    await gate.waitUntilStarted()
    connectionTask.cancel()
    gate.resume()
    await connectionTask.value

    #expect(connection.status == .connected)
    #expect(offlineClearCount == 0)
    #expect(try await session.requestContext() == oldContext)
    #expect(financeData.state == .loaded)
    #expect(financeData.accounts.map(\.id) == [lifecycleID(1)])
    #expect(await client.recordedCalls().count == LifecycleFinanceCall.allCases.count)
    #expect(notifications.didConnectCount == 1)
  }

  @Test("API-key persistence failure restores the prior session data")
  func apiKeyPersistenceFailureRestoresFinanceData() async throws {
    let oldSession = try StoredAPIKeySession(
      serverURL: #require(URL(string: "https://old.sure.example")),
      apiKey: "old-key",
      isVerified: true
    )
    let oldContext = try oldSession.requestContext()
    let snapshot = StoredCredentialSnapshot(session: .apiKey(oldSession))
    let credentials = LifecycleCredentialRepository(snapshot: snapshot)
    credentials.failNextReplace = true
    let session = SureSession(context: oldContext)
    let lifecycle = ApplicationConnectionLifecycle()
    var offlineClearCount = 0
    lifecycle.clearOfflineResponses = { offlineClearCount += 1 }
    let connection = SureConnection(
      initialState: SureConnectionInitialState(
        serverURL: oldSession.serverURL.absoluteString,
        credentials: snapshot,
        isExplicitlySignedOut: false,
        requestContext: oldContext,
        initializationError: nil
      ),
      session: session,
      credentials: credentials,
      preferences: LifecycleConnectionPreferences(
        serverURL: oldSession.serverURL.absoluteString
      ),
      oauth: LifecycleOAuthStub(),
      mobileSSO: UnavailableMobileSSOAuthenticator(),
      verify: { _ in },
      beginCredentialChange: { },
      endCredentialChange: { },
      lifecycle: lifecycle,
      accessGate: entitledTestGate()
    )
    let client = LifecycleFinanceDataClient(
      session: session,
      expectedContext: oldContext
    )
    let financeData = makeFinanceData(connection: connection, client: client)
    lifecycle.financeData = financeData
    connection.serverURL = "https://new.sure.example"
    connection.apiKey = "candidate-key"

    await connection.connectWithAPIKey()

    #expect(connection.isConfigured)
    #expect(connection.status == .failed("The Sure connection couldn’t be completed."))
    #expect(offlineClearCount == 0)
    #expect(try await session.requestContext() == oldContext)
    #expect(try credentials.loadCredentials() == snapshot)
    #expect(financeData.state == .loaded)
    #expect(financeData.accounts.map(\.id) == [lifecycleID(1)])
    let calls = await client.recordedCalls()
    #expect(calls.count == LifecycleFinanceCall.allCases.count)
    for call in LifecycleFinanceCall.allCases {
      #expect(calls.filter { $0 == call }.count == 1)
    }
  }

  private func makeFinanceData(
    connection: any ConnectionStateProviding,
    client: any FinanceDataClient
  ) -> FinanceDataStore {
    FinanceDataStore(
      connection: connection,
      client: client,
      calendar: Calendar(identifier: .gregorian),
      now: { Date(timeIntervalSince1970: 1_800_000_000) },
      syncInsights: { _ in }
    )
  }
}

private enum LifecycleFinanceCall: CaseIterable, Hashable {
  case balanceSheet
  case accounts
  case transactions
  case budgets
  case insights
}

private actor LifecycleFinanceDataClient: FinanceDataClient {
  private var session: SureSession
  private var expectedContext: SureRequestContext
  private var calls: [LifecycleFinanceCall] = []

  init(session: SureSession, expectedContext: SureRequestContext) {
    self.session = session
    self.expectedContext = expectedContext
  }

  func fetchBalanceSheet() async throws -> BalanceSheetRecord {
    try await record(.balanceSheet)
    let currency = lifecycleCurrency
    return BalanceSheetRecord(
      currency: currency,
      netWorth: DecimalMoney(amount: 1_000, currency: currency),
      assets: DecimalMoney(amount: 1_250, currency: currency),
      liabilities: DecimalMoney(amount: 250, currency: currency)
    )
  }

  func fetchAccounts() async throws -> [FinanceAccount] {
    try await record(.accounts)
    return [FinanceAccount(
      id: lifecycleID(1),
      name: "Checking",
      institution: "Sure",
      kind: .cash,
      balance: Money(minorUnits: 125_000, currency: lifecycleCurrency),
      tintName: "blue"
    )]
  }

  func fetchTransactions(
    in dateWindow: TransactionDateWindow
  ) async throws -> [FinanceTransaction] {
    try await record(.transactions)
    return [FinanceTransaction(
      id: lifecycleID(2),
      merchant: "Market",
      category: "Groceries",
      symbol: "cart.fill",
      date: try LocalDate(year: 2026, month: 8, day: 28),
      amount: Money(minorUnits: 2_500, currency: lifecycleCurrency),
      kind: .expense,
      accountID: lifecycleID(1)
    )]
  }

  func fetchBudgetCategories() async throws -> [BudgetCategory] {
    try await record(.budgets)
    return [BudgetCategory(
      id: lifecycleID(3),
      name: "Groceries",
      symbol: "cart.fill",
      spent: Money(minorUnits: 2_500, currency: lifecycleCurrency),
      limit: Money(minorUnits: 10_000, currency: lifecycleCurrency)
    )]
  }

  func fetchInsights() async throws -> [BackendInsight] {
    try await record(.insights)
    return [BackendInsight(
      id: "insight-1",
      type: "budget_on_track",
      title: "On track",
      body: "Spending is within the plan.",
      priority: "medium",
      status: "active",
      generatedAt: Date(timeIntervalSince1970: 1_800_000_000)
    )]
  }

  func recordedCalls() -> [LifecycleFinanceCall] {
    calls
  }

  private func record(_ call: LifecycleFinanceCall) async throws {
    guard try await session.requestContext() == expectedContext else {
      throw LifecycleTestError.unexpectedSession
    }
    calls.append(call)
  }
}

@MainActor
private final class CollectionRecorder: AnalyticsClient, DiagnosticsClient {
  private(set) var starts = 0
  private(set) var events = 0
  private(set) var resets = 0
  func start() { starts += 1 }
  func stop() {}
  func capture(_ event: UsageEvent) { events += 1 }
  func log(_ record: DiagnosticRecord) { events += 1 }
  func resetIdentity() { resets += 1 }
}

private final class LifecycleCredentialRepository: CredentialRepository, @unchecked Sendable {
  private var snapshot: StoredCredentialSnapshot
  var failNextReplace = false

  init(snapshot: StoredCredentialSnapshot = StoredCredentialSnapshot(session: nil)) {
    self.snapshot = snapshot
  }

  func loadCredentials() throws -> StoredCredentialSnapshot {
    snapshot
  }

  func replaceSession(_ session: StoredAuthenticatedSession?) throws {
    if failNextReplace {
      failNextReplace = false
      throw LifecycleTestError.persistence
    }
    snapshot = StoredCredentialSnapshot(session: session)
  }
}

private final class LifecycleConnectionPreferences: ConnectionPreferences, @unchecked Sendable {
  var hasConnected = false
  func hasConnectedToSure() -> Bool { hasConnected }
  func setHasConnectedToSure(_ connected: Bool) { hasConnected = connected }
  private var savedServerURL: String
  private var explicitlySignedOut = false

  init(serverURL: String) {
    savedServerURL = serverURL
  }

  func serverURL() -> String? { savedServerURL }
  func setServerURL(_ serverURL: String) { savedServerURL = serverURL }
  func isExplicitlySignedOut() -> Bool { explicitlySignedOut }
  var logoutCleanupPending = false
  func setExplicitlySignedOut(_ isSignedOut: Bool) { explicitlySignedOut = isSignedOut }
}

@MainActor
private struct LifecycleOAuthStub: OAuthAuthenticating {
  func signIn(serverURL: String) async throws -> PasskeyOAuthTokens {
    throw CancellationError()
  }

  func revoke(token: String, serverURL: String) async { }
}

@MainActor
private final class LifecycleNotificationSpy: AuthenticationNotificationLifecycle {
  private(set) var didConnectCount = 0

  func didConnect() async {
    didConnectCount += 1
  }

  func prepareForConnectionChange() async { }
  func prepareForLogout() async { }
}

@MainActor
private final class LifecycleCredentialChangeGate {
  private var didStart = false
  private var continuation: CheckedContinuation<Void, Never>?
  private var startWaiters: [CheckedContinuation<Void, Never>] = []

  func begin() async {
    didStart = true
    let waiters = startWaiters
    startWaiters.removeAll()
    waiters.forEach { $0.resume() }
    await withCheckedContinuation { continuation in
      self.continuation = continuation
    }
  }

  func end() { }

  func waitUntilStarted() async {
    guard !didStart else { return }
    await withCheckedContinuation { continuation in
      startWaiters.append(continuation)
    }
  }

  func resume() {
    continuation?.resume()
    continuation = nil
  }
}

private enum LifecycleTestError: Error {
  case persistence
  case unexpectedSession
}

private let lifecycleCurrency = CurrencyCode("USD")!

private func lifecycleID(_ value: Int) -> UUID {
  UUID(uuidString: String(
    format: "00000000-0000-4000-8000-%012d",
    value
  ))!
}
