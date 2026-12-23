import Foundation
import SureKit

@MainActor
struct FinanceAssembly {
  let remoteAssistant: any RemoteAssistantClient
  let financeData: FinanceDataStore
  let appleCardConnection: AppleCardConnectionStore
  let financeKitPublisher: any FinanceKitPublisherLifecycleHandling
  let financeKitSync: FinanceKitSyncStore
  let spendingComparison: SpendingComparisonStore
  let transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  let localTransactionHistoryStoreFactory: TransactionHistoryStoreFactory
  let transactionEditing: TransactionEditingStore
  let bills: BillsStore
  let bankConnections: BankConnectionsStore
  let investments: InvestmentsStore
  let rules: RulesStore
  let budgetOverview: BudgetOverviewStore
  let accountValues: AccountValuesStoreFactory
  let syncStatus: SyncStatusStore
  let accountManagement: AccountManagementStore
  let tags: TagsStore
  let transfers: TransfersStore
  let dataTransfer: DataTransferAssembly
  /// Nil when the ledger file could not be opened.
  let localLedger: (any LocalLedger)?

  init(
    connection services: ConnectionAssembly,
    analytics: any UsageAnalytics,
    diagnostics: any DiagnosticsLogging,
    syncInsights: @escaping ([BackendInsight]) -> Void
  ) {
    let connection = services.connection
    let apiClient = services.apiClient
    let transport = services.transport
    let accessGate = services.accessGate
    let lifecycle = services.lifecycle
    let controlPlane = FinanceKitControlPlaneClient(transport: transport)
    let syncTracking = FinanceKitSyncTracking { analytics.capture(.financeKitSync($0)) }
    let financeKitPublisher = FinanceKitPublisherController(gate: accessGate, syncTracking: syncTracking,
      remoteRenew: {
        let activation = try await controlPlane.renew(connectionID: $0)
        return (try activation.configuration(), activation.publisherCredential)
      },
      remoteRepair: {
        let activation = try await controlPlane.repair(connectionID: $0)
        return (try activation.configuration(), activation.publisherCredential)
      },
      remoteDisconnect: { try await controlPlane.disconnect(connectionID: $0.connectionID, serverURL: $0.serverURL) })
    let financeClient = SureAPIClient(transport: transport,
      walletConnectionID: { await financeKitPublisher.configuredConnectionID() })
    let cache = ServerReadCache(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("am.sure.insights/server-reads", isDirectory: true))
    let repository = CachedFinanceRepository(base: financeClient, history: apiClient,
      summaries: CashFlowAPIClient(transport: transport), cache: cache, gate: accessGate,
      identity: { [weak connection] in
        guard let server = connection?.connectedServerURL, let id = connection?.connectedSnapshotIdentity else { return nil }
        return (server, id)
      }, now: { .now },
      legacySnapshotURL: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("am.sure.insights/finance-overview-snapshot.json"),
      legacyResponsesURL: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("am.sure.insights/offline-responses"), remote: apiClient,
      writes: financeClient)
    lifecycle.clearOfflineResponses = { try await repository.clear() }
    let financeData = FinanceDataStore(connection: connection, client: repository,
      calendar: .autoupdatingCurrent, now: { .now }, summaries: repository,
      diagnostics: diagnostics, syncInsights: syncInsights)
    let financeKitConnector = FinanceKitAppleCardConnector(calendar: .autoupdatingCurrent)
    let appleCardConnection = AppleCardConnectionStore(
      connector: financeKitConnector
    )

    let spendingComparison = SpendingComparisonStore(
      client: repository,
      connection: connection,
      calendar: .autoupdatingCurrent,
      now: { .now },
      walletClient: WalletSpendingComparisonClient(
        transactions: financeKitConnector, calendar: .autoupdatingCurrent, now: { .now }
      ),
      walletAccess: appleCardConnection
    )

    let transactionHistoryStoreFactory = TransactionHistoryStoreFactory(
      client: repository,
      diagnostics: diagnostics,
      isOffline: { [weak connection] in !accessGate.isAllowed(for: connection?.connectedServerURL) },
      calendar: .autoupdatingCurrent,
      now: { .now }
    )
    let localLedger = Self.openLocalLedger()
    let localTransactionHistoryStoreFactory = TransactionHistoryStoreFactory(
      client: Self.makeLocalTransactionHistoryClient(ledger: localLedger, fallback: financeKitConnector),
      diagnostics: diagnostics,
      diagnosticSource: .wallet,
      calendar: .autoupdatingCurrent,
      now: { .now }
    )
    let bills = BillsStore(client: repository, history: repository, calendar: .autoupdatingCurrent, now: { .now },
      accounts: { financeData.accounts })
    transactionEditing = TransactionEditingStore(
      client: repository,
      accounts: { financeData.accounts },
      didChange: { change in
        transactionHistoryStoreFactory.apply(change)
        // Balances, budgets and whether a bill is paid all follow transactions.
        Task {
          await financeData.refresh()
          if bills.state != .idle { await bills.load() }
        }
      }
    )
    self.bills = bills
    bankConnections = BankConnectionsStore(client: repository)
    investments = InvestmentsStore(client: repository, calendar: .autoupdatingCurrent, now: { .now },
      accounts: { financeData.accounts },
      // Balances follow trades.
      didChange: { Task { await financeData.refresh() } })
    rules = RulesStore(client: repository, accounts: { financeData.accounts })
    budgetOverview = BudgetOverviewStore(client: repository)
    accountValues = AccountValuesStoreFactory(client: repository, calendar: .autoupdatingCurrent, now: { .now },
      accounts: { financeData.accounts },
      // A recorded value moves the account's balance and net worth.
      didChange: { Task { await financeData.refresh() } })
    syncStatus = SyncStatusStore(client: repository)
    accountManagement = Self.makeAccountManagement(connection: services)
    // A renamed or deleted tag is followed by the lists already on screen.
    let tags = TagsStore(client: repository, didChange: { transactionHistoryStoreFactory.apply($0) })
    transactionEditing.tagsStore = tags
    self.tags = tags
    transfers = TransfersStore(client: repository)
    dataTransfer = DataTransferAssembly(connection: services, repository: repository, accounts: { financeData.accounts })
    remoteAssistant = repository
    self.localLedger = localLedger
    self.financeData = financeData
    self.appleCardConnection = appleCardConnection
    self.financeKitPublisher = financeKitPublisher
    let syncPreferences = UserDefaultsFinanceKitSyncPreferences(defaults: .standard) { [weak connection] in
      connection?.connectedSnapshotIdentity
    }
    // A previous process may have saved new credentials before publisher cleanup.
    if syncPreferences.hasUnmatchedConsent {
      do { try financeKitPublisher.blockBackgroundDelivery() }
      catch { diagnostics.log(.cleanupFailed(.walletBackgroundDelivery)) }
    }
    self.financeKitSync = FinanceKitSyncStore(client: controlPlane, publisher: financeKitPublisher,
      preferences: syncPreferences, diagnostics: diagnostics, syncTracking: syncTracking,
      serverURL: { [weak connection] in connection?.connectedServerURL },
      sessionID: { [weak connection] in connection?.connectedSnapshotIdentity },
      currentAccounts: { [weak appleCardConnection] in
        guard let appleCardConnection, appleCardConnection.state == .authorized else { return [] }
        return appleCardConnection.accounts
      },
      accountsDidChange: { await financeData.refreshAccounts() })
    self.spendingComparison = spendingComparison
    self.transactionHistoryStoreFactory = transactionHistoryStoreFactory
    self.localTransactionHistoryStoreFactory = localTransactionHistoryStoreFactory
  }

  private static func openLocalLedger() -> SwiftDataLocalLedger? {
    // Logout erases the `am.sure.insights` directory. The ledger belongs to
    // the device, not the Sure session, so it is kept outside it.
    let storeURL = URL.applicationSupportDirectory.appending(path: "am.sure.local-ledger/Ledger.store")
    return try? SwiftDataLocalLedger.open(at: storeURL)
  }

  /// On-device accounts read from the ledger. If its file cannot be opened,
  /// they read Wallet directly, as they did before the ledger existed.
  private static func makeLocalTransactionHistoryClient(
    ledger: SwiftDataLocalLedger?, fallback: any TransactionHistoryClient
  ) -> any TransactionHistoryClient {
    guard let ledger else { return fallback }
    return LocalLedgerTransactionHistoryClient(
      ledger: ledger,
      importer: WalletLedgerImporter(source: FinanceKitWalletLedgerSource(), ledger: ledger, now: { .now }),
      calendar: .autoupdatingCurrent
    )
  }
}
