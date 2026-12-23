import SwiftUI
import SureKit

/// The enrollment remains pending until the UI test releases it. No live services run.
struct FixtureFinanceKitSyncScreen: View {
  @State private var sync: FinanceKitSyncStore
  private let gate: FixtureEnrollmentGate
  @State private var wallet: AppleCardConnectionStore
  private let accounts: (FinanceDataStore, TransactionHistoryStoreFactory)?
  private let hasSyncAccess: Bool

  init(rejection: FinanceKitBatchRejection? = nil, persistConsent: Bool = false, demo: Bool = false,
       accounts: (FinanceDataStore, TransactionHistoryStoreFactory)? = nil, hasAccess: Bool = true) {
    self.accounts = accounts
    self.hasSyncAccess = hasAccess
    _wallet = State(initialValue: AppleCardConnectionStore(connector: FixtureSyncWallet(denied: accounts != nil)))
    let preferences: any FinanceKitSyncPreferences
    if persistConsent {
      let defaults = UserDefaults(suiteName: "sure-ui-tests-wallet-consent")!
      if ProcessInfo.processInfo.environment["SURE_RESET_WALLET_CONSENT"] == "1" {
        defaults.removePersistentDomain(forName: "sure-ui-tests-wallet-consent")
      }
      preferences = UserDefaultsFinanceKitSyncPreferences(defaults: defaults) { "fixture" }
    } else {
      preferences = FixtureSyncPreferences()
      preferences.consentAcknowledged = rejection != nil || accounts != nil
    }
    let gate = FixtureEnrollmentGate()
    self.gate = gate
    let destination = demo ? SureDemoServer.baseURL : URL(string: "https://sure.example")!
    _sync = State(initialValue: FinanceKitSyncStore(
      client: FinanceKitControlPlaneClient(transport: SureAPITransport(
        baseURL: destination, dataTransport: FixtureUnusedTransport(),
        authorizer: UnauthenticatedRequestAuthorizer())),
      publisher: FixturePublisher(rejection: rejection), preferences: preferences,
      previewAvailable: true, serverURL: { destination }, sessionID: { "fixture" },
      walletPermission: { _ in true }, entitlementExpiration: { persistConsent ? nil : await gate.wait() },
      runSync: { _ in .notConfigured }))
  }

  var body: some View {
    NavigationStack {
      if let (data, factory) = accounts {
        AccountsView(data: data, hasSyncAccess: hasSyncAccess, appleCardConnection: wallet,
          transactionHistoryStoreFactory: factory, localTransactionHistoryStoreFactory: factory, walletSync: sync)
      } else {
        VStack {
          FinanceKitSyncView(sync: sync, wallet: wallet, hasSyncAccess: hasSyncAccess)
          Button("Finish fixture enrollment") { Task { await gate.resume() } }
        }
      }
    }
  }
}

private actor FixtureEnrollmentGate {
  private var continuation: CheckedContinuation<Date?, Never>?
  func wait() async -> Date? { await withCheckedContinuation { continuation = $0 } }
  func resume() { continuation?.resume(returning: nil); continuation = nil }
}

private struct FixturePublisher: FinanceKitPublisherLifecycleHandling {
  var rejection: FinanceKitBatchRejection?
  func requiresRepair() async -> Bool { rejection != nil }
  func sharingApproval() async -> FinanceKitSharingApproval? {
    guard rejection != nil else { return nil }
    return try? .init(serverURL: URL(string: "https://sure.example")!,
      accountIDs: [UUID(uuidString: "00000000-0000-4000-8000-000000000001")!], grantedAt: .distantPast)
  }
  func batchRejection() async -> FinanceKitBatchRejection? { rejection }
  func batchValidationIssue() async -> FinanceKitEventValidationIssue? {
    rejection == nil ? nil : .init(eventIndex: 7, field: .postedAt, rule: .requiredForBooked)
  }
  func install(configuration: FinanceKitPublisherConfiguration, credential: String, approval: FinanceKitSharingApproval) async throws { }
  func blockBackgroundDelivery() { }
  func configuredConnectionID() async -> UUID? {
    rejection == nil ? nil : UUID(uuidString: "20000000-0000-4000-8000-000000000001")
  }
  func renewCredential() async throws { }
  func repair() async throws { }
  func resumeIfConfigured() async { }
  func suspend() async { }
  func disconnect() async throws { }
}

private struct FixtureUnusedTransport: HTTPDataTransport {
  func data(for request: URLRequest) async throws -> (Data, URLResponse) { throw URLError(.notConnectedToInternet) }
}

private struct FixtureSyncWallet: AppleCardConnecting {
  let denied: Bool
  var isAvailable: Bool { true }
  func authorizationStatus() async throws -> AppleCardAuthorization { denied ? .denied : .authorized }
  func requestAuthorization() async throws -> AppleCardAuthorization { .authorized }
  func fetchAccounts() async throws -> [LocalFinancialAccount] {
    [.init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!,
      name: "Wallet fixture", institutionName: "Wallet", kind: .liability,
      balance: Money(minorUnits: 100, currency: CurrencyCode("USD")!)),
     .init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!,
      name: "Savings fixture", institutionName: "Wallet", kind: .asset,
      balance: Money(minorUnits: 2500, currency: CurrencyCode("USD")!))]
  }
}

@MainActor
private final class FixtureSyncPreferences: FinanceKitSyncPreferences {
  var consentWithdrawalPending = false
  var consentAcknowledged: Bool?
}
