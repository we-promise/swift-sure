import Foundation
import SureKit

/// Session policy sits above endpoints; the transport still enforces every network permit.
@MainActor
final class CachedFinanceRepository: RemoteAssistantClient, FinanceDataClient, TransactionHistoryClient, CashFlowProviding, SpendingComparisonClient, TransactionEditingClient, BillsClient, BankConnectionsClient {
  private let base: any FinanceDataClient
  private let remote: (any RemoteAssistantClient)?
  private let writes: (any TransactionEditingClient & BillsClient & BankConnectionsClient)?
  private let history: any TransactionHistoryClient
  private let summaries: any CashFlowProviding
  private let cache: ServerReadCache
  private let gate: BackendAccessGate
  private let identity: () -> (URL, String)?
  private let now: () -> Date
  private let legacySnapshotURL: URL?
  private let legacyResponsesURL: URL?
  private(set) var metadata: [String: ReadMetadata] = [:]
  private var metadataScope: String?
  private var generation = 0
  private var resourceRevisions: [String: Int] = [:]
  private var summaryTasks: [SpendingMonth: Task<CashFlow, Error>] = [:]

  init(base: any FinanceDataClient, history: any TransactionHistoryClient,
       summaries: any CashFlowProviding, cache: ServerReadCache, gate: BackendAccessGate,
       identity: @escaping () -> (URL, String)?, now: @escaping () -> Date,
       legacySnapshotURL: URL? = nil, legacyResponsesURL: URL? = nil, remote: (any RemoteAssistantClient)? = nil,
       writes: (any TransactionEditingClient & BillsClient & BankConnectionsClient)? = nil) {
    self.remote = remote; self.writes = writes
    self.base = base; self.history = history; self.summaries = summaries
    self.cache = cache; self.gate = gate; self.identity = identity; self.now = now
    self.legacySnapshotURL = legacySnapshotURL; self.legacyResponsesURL = legacyResponsesURL
  }

  func fetchConversations() async throws -> [AssistantConversation] {
    guard let remote else { throw DataFailure.unavailable }
    return try await read(key: "chats", fetch: { try await remote.fetchConversations() },
      encode: { try JSONEncoder().encode($0) }, decode: { try JSONDecoder().decode([AssistantConversation].self, from: $0) })
  }
  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    guard let remote else { throw DataFailure.unavailable }
    return try await read(key: "chat/" + id.uuidString, fetch: { try await remote.fetchConversation(id: id) },
      encode: { try JSONEncoder().encode($0) }, decode: { try JSONDecoder().decode(AssistantConversationDetail.self, from: $0) })
  }
  func createChat(title: String) async throws -> UUID {
    try await writeChat({ try await $0.createChat(title: title) }, change: { .refresh($0) })
  }

  func renameChat(id: UUID, title: String) async throws {
    try await writeChat({ try await $0.renameChat(id: id, title: title) }, change: { .renamed(id, title) })
  }

  func deleteChat(id: UUID) async throws {
    try await writeChat({ try await $0.deleteChat(id: id) }, change: { .deleted(id) })
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    try await writeChat({ try await $0.sendMessage(content, chatID: chatID) }, change: { _ in .refresh(chatID) })
  }

  private func writeChat<Value>(_ call: (any RemoteAssistantClient) async throws -> Value,
                                change: (Value) -> ChatDownloadChange) async throws -> Value {
    guard let remote else { throw DataFailure.unavailable }
    guard let scope = currentScope else { throw DataFailure.authentication }
    let request = generation
    let result = try await liveSession { try await call(remote) }
    guard request == generation, scope == currentScope else { throw CancellationError() }
    let update = change(result)
    resourceRevisions["chats", default: 0] &+= 1
    resourceRevisions["chat/" + update.id.uuidString, default: 0] &+= 1
    await cache.apply(update, scope: scope)
    guard request == generation, scope == currentScope else { throw CancellationError() }
    return result
  }

  // Send the write first. Only a confirmed result may change downloads.
  private func writeTransaction<Value>(_ call: (any TransactionEditingClient & BillsClient & BankConnectionsClient) async throws -> Value,
                                       change: (Value) -> TransactionListChange) async throws -> Value {
    guard let scope = currentScope else { throw DataFailure.authentication }
    let request = generation
    let result = try await live(call)
    guard request == generation, scope == currentScope else { throw CancellationError() }
    let update = change(result)
    resourceRevisions["transactions", default: 0] &+= 1
    for read in transactionReads where read.scope == scope { read.changes.append(update) }
    await cache.apply(update, scope: scope)
    guard request == generation, scope == currentScope else { throw CancellationError() }
    return result
  }

  private func saveTransaction(_ call: (any TransactionEditingClient) async throws -> FinanceTransaction) async throws -> FinanceTransaction {
    try await writeTransaction({ try await call($0) }, change: { .transaction(.saved($0)) })
  }

  func fetchCategories() async throws -> [TransactionCategory] { try await live { try await $0.fetchCategories() } }
  func createTransaction(_ draft: TransactionDraft, accountID: UUID, externalID: UUID) async throws -> FinanceTransaction {
    try await saveTransaction { try await $0.createTransaction(draft, accountID: accountID, externalID: externalID) }
  }
  func updateTransaction(id: UUID, _ changes: TransactionUpdate) async throws -> FinanceTransaction {
    try await saveTransaction { try await $0.updateTransaction(id: id, changes) }
  }
  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction {
    try await saveTransaction { try await $0.setTransactionCategory(id: id, categoryID: categoryID) }
  }
  func deleteTransaction(id: UUID) async throws {
    try await writeTransaction({ try await $0.deleteTransaction(id: id) }, change: { .transaction(.deleted(id)) })
  }
  func fetchBills() async throws -> [Bill] { try await live { try await $0.fetchBills() } }
  func createBill(_ draft: BillDraft) async throws -> Bill { try await live { try await $0.createBill(draft) } }
  func setBill(id: UUID, tracked: Bool) async throws { try await live { try await $0.setBill(id: id, tracked: tracked) } }
  // Sync times are read live too: a downloaded copy would claim a bank
  // looked fine when it may have failed since.
  func fetchBankConnections() async throws -> [BankConnection] { try await live { try await $0.fetchBankConnections() } }
  // Tags, merchants, new categories and transfers are live for the same reason as transactions.
  func createCategory(name: String) async throws -> TransactionCategory { try await live { try await $0.createCategory(name: name) } }
  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction {
    try await saveTransaction { try await $0.setTransactionTags(id: id, tagIDs: tagIDs) }
  }
  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction {
    try await saveTransaction { try await $0.setTransactionMerchant(id: id, merchantID: merchantID) }
  }
  func fetchTags() async throws -> [TransactionTag] { try await live { try await $0.fetchTags() } }
  func createTag(name: String) async throws -> TransactionTag { try await live { try await $0.createTag(name: name) } }
  func renameTag(id: UUID, name: String) async throws -> TransactionTag {
    try await writeTransaction({ try await $0.renameTag(id: id, name: name) }, change: { .tag(.renamed($0)) })
  }
  func deleteTag(id: UUID) async throws {
    try await writeTransaction({ try await $0.deleteTag(id: id) }, change: { .tag(.removed(id)) })
  }
  func fetchMerchants() async throws -> [TransactionMerchant] { try await live { try await $0.fetchMerchants() } }
  func fetchTransfers() async throws -> [MatchedTransfer] { try await live { try await $0.fetchTransfers() } }
  func fetchRejectedTransfers() async throws -> [RejectedTransfer] { try await live { try await $0.fetchRejectedTransfers() } }

  private func live<Value>(_ call: (any TransactionEditingClient & BillsClient & BankConnectionsClient) async throws -> Value) async throws -> Value {
    guard let writes else { throw DataFailure.unavailable }
    guard identity() != nil else { throw DataFailure.authentication }
    let permit = try gate.permit(for: identity()?.0)
    let scope = currentScope
    let value = try await call(writes)
    try gate.validateResponse(permit, for: identity()?.0)
    // The answer belongs to the server that was connected when it was asked.
    guard scope == currentScope else { throw CancellationError() }
    return value
  }

  /// The same live path for account values and sync status, whose calls are
  /// in `CachedFinanceRepository+AccountValues.swift`.
  func liveAccountValues<Value>(_ call: (any AccountValuesClient & SyncStatusClient) async throws -> Value) async throws -> Value {
    try await live { writes -> Value in
      guard let client = writes as? (any AccountValuesClient & SyncStatusClient) else { throw DataFailure.unavailable }
      return try await call(client)
    }
  }

  func fetchBalanceSheet() async throws -> BalanceSheetRecord {
    try await resource("balance-sheet", get: { try await base.fetchBalanceSheet() },
      put: { $0.balanceSheet = $1 }, take: { guard let value = $0.balanceSheet else { throw DataFailure.malformed }; return value })
  }
  func fetchAccounts() async throws -> [FinanceAccount] {
    try await resource("accounts", get: {
      let scope = currentScope
      let previous = if let scope, let entry = try? await cache.read(scope: scope, key: "accounts") {
        (try? FinanceDataSnapshotCodec().decode(entry.payload).accounts) ?? []
      } else { [FinanceAccount]() }
      var accounts = try await base.fetchAccounts()
      // Provenance survives stopping uploads, but only for still-present account
      // IDs inside the same authenticated cache scope. Logout clears this cache.
      guard scope == currentScope else { throw CancellationError() }
      for index in accounts.indices where accounts[index].walletSourceAccountID == nil {
        accounts[index].walletSourceAccountID = previous.first { $0.id == accounts[index].id }?.walletSourceAccountID
      }
      return accounts
    }, put: { $0.accounts = $1 }, take: { $0.accounts })
  }
  func fetchBudgetCategories() async throws -> [BudgetCategory] {
    try await resource("budgets", get: { try await base.fetchBudgetCategories() }, put: { $0.budgets = $1 }, take: { $0.budgets })
  }
  func acknowledgeInsight(id: UUID, requiredServerURL: URL?) async throws {
    guard let (server, _) = identity(), let scope = currentScope else { throw DataFailure.authentication }
    guard requiredServerURL == nil || requiredServerURL == server else { throw CancellationError() }
    let request = generation
    let permit = try gate.permit(for: server)
    let lease = await cache.lease()
    guard scope == currentScope, request == generation else { throw CancellationError() }
    try await base.acknowledgeInsight(id: id, requiredServerURL: server)
    try Task.checkCancellation()
    try gate.validate(permit, for: identity()?.0)
    guard scope == currentScope, request == generation else { throw CancellationError() }
    // Fence pre-acknowledgment reads before changing the downloaded feed.
    resourceRevisions["insights", default: 0] &+= 1
    try await cache.updatePayload(scope: scope, key: "insights", lease: lease) { payload in
      var snapshot = try FinanceDataSnapshotCodec().decode(payload)
      snapshot.insights.removeAll { UUID(uuidString: $0.id) == id }
      return try FinanceDataSnapshotCodec().encode(snapshot)
    }
    guard scope == currentScope, request == generation else { throw CancellationError() }
  }

  func fetchInsights() async throws -> [BackendInsight] {
    try await resource("insights", get: { try await base.fetchInsights() }, put: { $0.insights = $1 }, take: { $0.insights })
  }
  func fetchTransactions(in dateWindow: TransactionDateWindow) async throws -> [FinanceTransaction] {
    try await fetchTransactions(TransactionHistoryRequest(dateWindow: dateWindow))
  }
  func transactionMetadata(for request: TransactionHistoryRequest) async -> ReadMetadata? { await readMetadata(for: Self.transactionKey(request)) }

  /// A read crossing a write may still supply a first screen. Replay only
  /// confirmed changes on its validated rows and never persist the old reply.
  private final class TransactionRead {
    let scope: String
    var rows: [FinanceTransaction]?
    var changes: [TransactionListChange] = []
    init(scope: String) { self.scope = scope }
  }
  private var transactionReads: [TransactionRead] = []

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    guard let scope = currentScope else { throw DataFailure.authentication }
    let generation = self.generation
    let lease = await cache.lease()
    guard scope == currentScope, generation == self.generation else { throw CancellationError() }
    let read = TransactionRead(scope: scope)
    transactionReads.append(read)
    defer { transactionReads.removeAll { $0 === read } }
    let pointer = TransactionWindowPointer(request)
    let key = Self.transactionKey(request)
    do {
      read.rows = try await resource(key, window: pointer, get: {
        let records = try await history.fetchTransactions(request)
        guard records.allSatisfy({ request.dateWindow.contains($0.date) && (request.accountID == nil || $0.accountID == request.accountID) }) else {
          throw DataFailure.malformed
        }
        read.rows = records
        return records
      }, put: { $0.transactions = $1 }, take: { $0.transactions })
    } catch {
      guard DataFailure(error) == .cancelled, !read.changes.isEmpty, read.rows != nil else { throw error }
    }
    if read.changes.isEmpty, let info = metadata[key], info.source == .server, info.failure == nil,
       let payload = try? JSONEncoder().encode(pointer) {
      try? await cache.write(.init(fetchedAt: info.fetchedAt, payload: payload), scope: scope,
        key: Self.latestWindowKey(request.accountID), lease: lease)
    }
    try Task.checkCancellation()
    guard scope == currentScope, generation == self.generation, var rows = read.rows else { throw CancellationError() }
    for change in read.changes {
      change.apply(to: &rows, accountID: request.accountID, window: request.dateWindow)
    }
    return rows
  }

  func latestDownloadedTransactions(accountID: UUID?) async -> DownloadedTransactionWindow? {
    guard let scope = currentScope else { return nil }
    let generation = self.generation
    let revision = resourceRevisions["transactions", default: 0]
    guard let pointer = try? await cache.read(scope: scope, key: Self.latestWindowKey(accountID)),
          let window = try? JSONDecoder().decode(TransactionWindowPointer.self, from: pointer.payload),
          window.accountID == accountID,
          let request = window.request,
          let entry = try? await cache.read(scope: scope, key: Self.transactionKey(request)),
          let snapshot = try? FinanceDataSnapshotCodec().decode(entry.payload),
          revision == resourceRevisions["transactions", default: 0],
          currentScope == scope, self.generation == generation else { return nil }
    return DownloadedTransactionWindow(request: request, transactions: snapshot.transactions,
      metadata: ReadMetadata(fetchedAt: entry.fetchedAt, source: .cache))
  }

  nonisolated static func latestWindowKey(_ accountID: UUID?) -> String { "latest-transactions/" + (accountID?.uuidString ?? "all") }

  func fetchSummary(for month: SpendingMonth) async throws -> CashFlow {
    if let task = summaryTasks[month] { return try await task.value }
    let request = generation
    let task = Task { @MainActor in
      try await read(key: Self.summaryKey(month), fetch: { try await summaries.fetchSummary(for: month) },
        encode: { try JSONEncoder().encode(CashFlowDTO($0)) },
        decode: { try JSONDecoder().decode(CashFlowDTO.self, from: $0).record() })
    }
    summaryTasks[month] = task
    defer { if request == generation { summaryTasks[month] = nil } }
    return try await task.value
  }
  func comparisonMetadata(for month: SpendingMonth) async -> ReadMetadata? { await readMetadata(for: Self.summaryKey(month)) }

  func fetchComparison(for month: SpendingMonth) async throws -> SpendingComparison {
    try await fetchSummary(for: month).comparison
  }

  func clear() async throws {
    generation &+= 1
    metadataScope = nil
    summaryTasks.values.forEach { $0.cancel() }
    summaryTasks.removeAll()
    metadata.removeAll()
    try await cache.removeAll()
    try await cache.removeLegacyFiles([legacySnapshotURL, legacyResponsesURL].compactMap { $0 })
  }

  func cachedSnapshot() async -> FinanceDataSnapshot? {
    guard let (server, id) = identity() else { return nil }
    let scope = server.absoluteString + "\n" + id
    prepareMetadata(scope)
    let request = generation
    let revision = resourceRevisions["transactions", default: 0]
    let lease = await cache.lease()
    guard generation == request else { return nil }
    if let legacySnapshotURL { try? await cache.migrateLegacySnapshot(at: legacySnapshotURL, server: server, identity: id, lease: lease) }
    guard currentScope == scope, generation == request else { return nil }
    var snapshot = emptySnapshot(server: server, id: id)
    for key in ["balance-sheet", "accounts", "budgets", "insights", "legacy-preview"] {
      guard let entry = try? await cache.read(scope: scope, key: key),
            let value = try? FinanceDataSnapshotCodec().decode(entry.payload),
            currentScope == scope, generation == request else { continue }
      metadata[key] = ReadMetadata(fetchedAt: entry.fetchedAt, source: .cache)
      switch key {
      case "balance-sheet": snapshot.balanceSheet = value.balanceSheet
      case "accounts": snapshot.accounts = value.accounts
      case "budgets": snapshot.budgets = value.budgets
      case "insights": snapshot.insights = value.insights
      case "legacy-preview": snapshot.transactions = value.transactions
      default: break
      }
    }
    if let downloaded = await latestDownloadedTransactions(accountID: nil) {
      snapshot.transactions = downloaded.transactions
      metadata["legacy-preview"] = downloaded.metadata
    }
    guard currentScope == scope, generation == request, !metadata.isEmpty else { return nil }
    if revision != resourceRevisions["transactions", default: 0] {
      snapshot.transactions = []
      metadata["legacy-preview"] = nil
    }
    // A composite snapshot cannot claim that every resource has the newest timestamp.
    snapshot.lastUpdated = metadata.values.map(\.fetchedAt).min()
    return snapshot
  }

  func readMetadata(for key: String) async -> ReadMetadata? { metadataScope == currentScope ? metadata[key] : nil }

  private func prepareMetadata(_ scope: String) {
    if metadataScope != scope { metadata.removeAll(); metadataScope = scope }
  }

  nonisolated static func transactionKey(_ request: TransactionHistoryRequest) -> String {
    "transactions/\(request.accountID?.uuidString ?? "all")/\(request.startDate.iso8601String)/\(request.endDate.iso8601String)"
  }
  static func summaryKey(_ month: SpendingMonth) -> String { "summary/\(month.start.iso8601String)" }

  private var currentScope: String? {
    guard let (server, id) = identity() else { return nil }
    return server.absoluteString + "\n" + id
  }

  private func resource<Value>(_ key: String, window: TransactionWindowPointer? = nil, get: () async throws -> Value,
      put: (inout FinanceDataSnapshot, Value) -> Void, take: (FinanceDataSnapshot) throws -> Value) async throws -> Value {
    guard let (server, id) = identity() else { throw DataFailure.authentication }
    return try await read(key: key, window: window, fetch: get, encode: { value in
      var snapshot = emptySnapshot(server: server, id: id)
      put(&snapshot, value)
      return try FinanceDataSnapshotCodec().encode(snapshot)
    }, decode: { try take(FinanceDataSnapshotCodec().decode($0)) })
  }

  private func read<Value>(key: String, window: TransactionWindowPointer? = nil, fetch: () async throws -> Value,
      encode: (Value) throws -> Data, decode: (Data) throws -> Value) async throws -> Value {
    guard let scope = currentScope else { throw DataFailure.authentication }
    prepareMetadata(scope)
    let request = generation
    let revisionKey = window == nil ? key : "transactions"
    let revision = resourceRevisions[revisionKey, default: 0]
    let lease = await cache.lease()
    guard currentScope == scope, generation == request, revision == resourceRevisions[revisionKey, default: 0] else { throw CancellationError() }
    do {
      let permit = try gate.permit(for: identity()?.0)
      let value = try await fetch()
      try Task.checkCancellation()
      try gate.validate(permit, for: identity()?.0)
      guard currentScope == scope, generation == request, revision == resourceRevisions[revisionKey, default: 0] else { throw CancellationError() }
      let fetchedAt = now()
      var storageFailure: DataFailure?
      do {
        try await cache.write(.init(fetchedAt: fetchedAt, payload: encode(value), window: window), scope: scope, key: key, lease: lease)
      } catch is CancellationError { throw CancellationError() }
      catch { storageFailure = .persistence }
      try Task.checkCancellation()
      try gate.validate(permit, for: identity()?.0)
      guard currentScope == scope, generation == request, revision == resourceRevisions[revisionKey, default: 0] else { throw CancellationError() }
      metadata[key] = ReadMetadata(fetchedAt: fetchedAt, source: .server, failure: storageFailure)
      return value
    } catch {
      let failure = DataFailure(error)
      guard failure.allowsCachedRead else { throw failure }
      guard let entry = try? await cache.read(scope: scope, key: key) else { throw failure }
      let value = try decode(entry.payload)
      try Task.checkCancellation()
      guard currentScope == scope, generation == request, revision == resourceRevisions[revisionKey, default: 0] else { throw CancellationError() }
      metadata[key] = ReadMetadata(fetchedAt: entry.fetchedAt, source: .cache, failure: failure)
      return value
    }
  }

  private func emptySnapshot(server: URL, id: String) -> FinanceDataSnapshot {
    FinanceDataSnapshot(serverURL: server, connectionIdentity: id, balanceSheet: nil,
      accounts: [], transactions: [], budgets: [], insights: [], lastUpdated: nil)
  }

  /// Imports, exports and family settings keep their clients in their own
  /// files (`DataTransferRepository`). Their calls run here, under the same
  /// session checks as `live`, and are never cached.
  func liveSession<Value>(_ call: () async throws -> Value) async throws -> Value {
    guard identity() != nil else { throw DataFailure.authentication }
    let permit = try gate.permit(for: identity()?.0)
    let scope = currentScope
    let value = try await call()
    try gate.validate(permit, for: identity()?.0)
    // The answer belongs to the server that was connected when it was asked.
    guard scope == currentScope else { throw CancellationError() }
    return value
  }
}

// Investments are read and written live, like transactions: a downloaded
// holding or trade could show a write that never went through. The cast
// leaves the live client's type as it was; the production client conforms.
extension CachedFinanceRepository: InvestmentsClient {
  func fetchHoldings(accountID: UUID?, from start: LocalDate) async throws -> [Holding] {
    try await investments { try await $0.fetchHoldings(accountID: accountID, from: start) }
  }
  func fetchTrades(accountID: UUID?, from start: LocalDate) async throws -> [Trade] {
    try await investments { try await $0.fetchTrades(accountID: accountID, from: start) }
  }
  func createTrade(_ draft: TradeDraft) async throws { try await investments { try await $0.createTrade(draft) } }
  func updateTrade(id: UUID, _ change: TradeChange) async throws -> Trade {
    try await investments { try await $0.updateTrade(id: id, change) }
  }
  func deleteTrade(id: UUID) async throws { try await investments { try await $0.deleteTrade(id: id) } }
  func fetchSecurities() async throws -> [InvestmentSecurity] { try await investments { try await $0.fetchSecurities() } }
  func fetchSecurity(id: UUID) async throws -> InvestmentSecurity {
    try await investments { try await $0.fetchSecurity(id: id) }
  }
  func fetchSecurityPrices(securityID: UUID, from start: LocalDate) async throws -> [SecurityPrice] {
    try await investments { try await $0.fetchSecurityPrices(securityID: securityID, from: start) }
  }

  private func investments<Value>(_ call: (any InvestmentsClient) async throws -> Value) async throws -> Value {
    try await live { client in
      guard let client = client as? any InvestmentsClient else { throw DataFailure.unavailable }
      return try await call(client)
    }
  }
}

// Bill edits, rules and the budget overview: all live, none cached.
extension CachedFinanceRepository: RulesClient, BudgetOverviewClient {
  func updateBill(id: UUID, _ changes: BillChanges) async throws -> Bill {
    try await live { try await $0.updateBill(id: id, changes) }
  }
  func deleteBill(id: UUID) async throws { try await live { try await $0.deleteBill(id: id) } }

  func fetchRules() async throws -> [TransactionRule] { try await liveRules { try await $0.fetchRules() } }
  func fetchRule(id: UUID) async throws -> TransactionRule { try await liveRules { try await $0.fetchRule(id: id) } }
  func fetchRuleRuns(ruleID: UUID?) async throws -> [TransactionRuleRun] {
    try await liveRules { try await $0.fetchRuleRuns(ruleID: ruleID) }
  }
  func fetchRuleNames() async throws -> [UUID: String] { try await liveRules { try await $0.fetchRuleNames() } }
  func fetchBudgetOverview() async throws -> BudgetOverview? {
    try await live { client in
      guard let client = client as? any BudgetOverviewClient else { throw DataFailure.unavailable }
      return try await client.fetchBudgetOverview()
    }
  }

  // The live client is declared above by the protocols it had when this was
  // written. Asking it for one more here keeps that declaration untouched; a
  // client without rules reads as a server without them.
  private func liveRules<Value>(_ call: (any RulesClient) async throws -> Value) async throws -> Value {
    try await live { client in
      guard let client = client as? any RulesClient else { throw DataFailure.unavailable }
      return try await call(client)
    }
  }
}
