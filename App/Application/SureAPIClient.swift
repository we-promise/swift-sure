import Foundation

struct SureAPIClient {
  private var transport: SureAPITransport
  private var walletConnectionID: @Sendable () async -> UUID?
  private var chatPollingPolicy: ChatPollingPolicy

  init(
    transport: SureAPITransport,
    chatPollingPolicy: ChatPollingPolicy = .live,
    walletConnectionID: @escaping @Sendable () async -> UUID? = { nil }
  ) {
    self.walletConnectionID = walletConnectionID
    self.transport = transport
    self.chatPollingPolicy = chatPollingPolicy
  }

  func verifyConnection() async throws {
    try await AccountsAPIClient(transport: transport).verifyAccess()
  }

  func registerPushSubscription(token: String, environment: APNsEnvironment, deviceKey: String? = nil) async throws -> UUID {
    try await PushSubscriptionsAPIClient(transport: transport)
      .register(token: token, environment: environment, deviceKey: deviceKey)
  }

  func unregisterPushSubscription(id: UUID) async throws {
    try await PushSubscriptionsAPIClient(transport: transport).unregister(id: id)
  }

  func fetchConversations() async throws -> [AssistantConversation] {
    try await ChatsAPIClient(
      transport: transport,
      pollingPolicy: chatPollingPolicy
    )
    .fetchAll()
    .map {
      AssistantConversation(id: $0.id, title: $0.title, updatedAt: $0.updatedAt)
    }
  }

  func fetchConversation(id: UUID) async throws -> AssistantConversationDetail {
    let response = try await ChatsAPIClient(
      transport: transport,
      pollingPolicy: chatPollingPolicy
    )
    .fetch(id: id)
    return AssistantConversationDetail(
      conversation: AssistantConversation(
        id: response.id,
        title: response.title,
        updatedAt: response.updatedAt
      ),
      messages: response.messages.map {
        AssistantMessage(
          id: $0.id,
          role: $0.role == .user ? .user : .assistant,
          content: $0.content,
          date: $0.createdAt
        )
      }
    )
  }

  func createChat(title: String) async throws -> UUID {
    try await ChatsAPIClient(
      transport: transport,
      pollingPolicy: chatPollingPolicy
    )
    .create(title: title)
  }

  func renameChat(id: UUID, title: String) async throws {
    try await ChatsAPIClient(transport: transport, pollingPolicy: chatPollingPolicy).rename(id: id, title: title)
  }

  func deleteChat(id: UUID) async throws {
    try await ChatsAPIClient(transport: transport, pollingPolicy: chatPollingPolicy).delete(id: id)
  }

  func sendMessage(_ content: String, chatID: UUID) async throws -> String {
    try await ChatsAPIClient(
      transport: transport,
      pollingPolicy: chatPollingPolicy
    )
    .sendMessage(content, chatID: chatID)
  }

  func fetchAccounts() async throws -> [FinanceAccount] {
    var accounts = try await AccountsAPIClient(transport: transport)
      .fetchAll()
      .map(FinancePresentationMapping.account)
    if let connectionID = await walletConnectionID() {
      let mappings = try await FinanceKitControlPlaneClient(transport: transport)
        .accountMappings(connectionID: connectionID)
      // Match stable server IDs only. Names and equal balances are not identity.
      for index in accounts.indices {
        accounts[index].walletSourceAccountID = mappings.first { $0.accountID == accounts[index].id }?.sourceID
      }
    }
    return accounts
  }

  func fetchBalanceSheet() async throws -> BalanceSheetRecord {
    try await BalanceSheetAPIClient(transport: transport).fetch()
  }

  func fetchTransactions(in dateWindow: TransactionDateWindow) async throws -> [FinanceTransaction] {
    try await TransactionsAPIClient(transport: transport)
      .fetchAll(query: TransactionQuery(dateWindow: dateWindow))
      .map(FinancePresentationMapping.transaction)
      .sorted { $0.date > $1.date }
  }

  func fetchTransactions(_ request: TransactionHistoryRequest) async throws -> [FinanceTransaction] {
    try await TransactionsAPIClient(transport: transport)
      .fetchAll(query: TransactionQuery(historyRequest: request))
      .map(FinancePresentationMapping.transaction)
      .sorted { $0.date > $1.date }
  }

  func fetchBudgetCategories() async throws -> [BudgetCategory] {
    try await BudgetsAPIClient(transport: transport)
      .fetchCurrentBudgetCategories()
      .map(BudgetPresentationMapping.category)
  }

  func acknowledgeInsight(id: UUID, requiredServerURL: URL?) async throws {
    try await InsightsAPIClient(transport: transport).acknowledgeInsight(id: id, requiredServerURL: requiredServerURL)
  }

  func fetchInsights() async throws -> [BackendInsight] {
    try await InsightsAPIClient(transport: transport).fetchInsights()
  }

  func fetchCategories() async throws -> [TransactionCategory] {
    try await CategoriesAPIClient(transport: transport).fetchAll()
  }

  func createTransaction(_ draft: TransactionDraft, accountID: UUID, externalID: UUID) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).create(draft, accountID: accountID, externalID: externalID)
    )
  }

  func updateTransaction(id: UUID, _ changes: TransactionUpdate) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).update(id: id, changes)
    )
  }

  func setTransactionCategory(id: UUID, categoryID: UUID) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).setCategory(id: id, categoryID: categoryID)
    )
  }

  func deleteTransaction(id: UUID) async throws {
    try await TransactionsAPIClient(transport: transport).delete(id: id)
  }

  func fetchBills() async throws -> [Bill] {
    try await RecurringTransactionsAPIClient(transport: transport).fetchAll()
  }

  func createBill(_ draft: BillDraft) async throws -> Bill {
    try await RecurringTransactionsAPIClient(transport: transport).create(draft)
  }

  func setBill(id: UUID, tracked: Bool) async throws {
    try await RecurringTransactionsAPIClient(transport: transport).setTracked(tracked, id: id)
  }

  func fetchBankConnections() async throws -> [BankConnection] {
    try await ProviderConnectionsAPIClient(transport: transport).fetchAll()
  }

  func fetchValuations(accountID: UUID) async throws -> [AccountValuation] {
    try await ValuationsAPIClient(transport: transport).fetchAll(accountID: accountID)
  }

  func createValuation(_ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    try await ValuationsAPIClient(transport: transport).create(draft, accountID: accountID)
  }

  func updateValuation(id: UUID, _ draft: AccountValuationDraft, accountID: UUID) async throws -> AccountValuation {
    try await ValuationsAPIClient(transport: transport).update(id: id, draft, accountID: accountID)
  }

  func fetchBalances(_ request: AccountBalanceRequest) async throws -> [AccountBalancePoint] {
    try await BalancesAPIClient(transport: transport).fetchAll(request)
  }

  func fetchLatestSync() async throws -> SyncRecord? {
    try await SyncsAPIClient(transport: transport).fetchLatest()
  }

  func fetchRecentSyncs() async throws -> SyncHistoryPage {
    try await SyncsAPIClient(transport: transport).fetchRecent()
  }

  func createCategory(name: String) async throws -> TransactionCategory {
    try await CategoriesAPIClient(transport: transport).create(name: name)
  }

  func setTransactionTags(id: UUID, tagIDs: [UUID]) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).setTags(id: id, tagIDs: tagIDs)
    )
  }

  func setTransactionMerchant(id: UUID, merchantID: UUID) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).setMerchant(id: id, merchantID: merchantID)
    )
  }

  func fetchTags() async throws -> [TransactionTag] {
    try await TagsAPIClient(transport: transport).fetchAll()
  }

  func createTag(name: String) async throws -> TransactionTag {
    try await TagsAPIClient(transport: transport).create(name: name)
  }

  func renameTag(id: UUID, name: String) async throws -> TransactionTag {
    try await TagsAPIClient(transport: transport).rename(id: id, name: name)
  }

  func deleteTag(id: UUID) async throws {
    try await TagsAPIClient(transport: transport).delete(id: id)
  }

  func fetchMerchants() async throws -> [TransactionMerchant] {
    try await MerchantsAPIClient(transport: transport).fetchAll()
  }

  func fetchTransfers() async throws -> [MatchedTransfer] {
    try await TransfersAPIClient(transport: transport).fetchTransfers()
  }

  func fetchRejectedTransfers() async throws -> [RejectedTransfer] {
    try await TransfersAPIClient(transport: transport).fetchRejectedTransfers()
  }
}

extension SureAPIClient: FinanceDataClient, RemoteAssistantClient, TransactionHistoryClient, TransactionEditingClient, BillsClient, BankConnectionsClient { }

extension SureAPIClient: InvestmentsClient {
  func fetchHoldings(accountID: UUID?, from start: LocalDate) async throws -> [Holding] {
    try await HoldingsAPIClient(transport: transport).fetchAll(accountID: accountID, from: start)
  }

  func fetchTrades(accountID: UUID?, from start: LocalDate) async throws -> [Trade] {
    try await TradesAPIClient(transport: transport).fetchAll(accountID: accountID, from: start)
  }

  func createTrade(_ draft: TradeDraft) async throws {
    try await TradesAPIClient(transport: transport).create(draft)
  }

  func updateTrade(id: UUID, _ change: TradeChange) async throws -> Trade {
    try await TradesAPIClient(transport: transport).update(id: id, change)
  }

  func deleteTrade(id: UUID) async throws {
    try await TradesAPIClient(transport: transport).delete(id: id)
  }

  func fetchSecurities() async throws -> [InvestmentSecurity] {
    try await SecuritiesAPIClient(transport: transport).fetchAll()
  }

  func fetchSecurity(id: UUID) async throws -> InvestmentSecurity {
    try await SecuritiesAPIClient(transport: transport).fetch(id: id)
  }

  func fetchSecurityPrices(securityID: UUID, from start: LocalDate) async throws -> [SecurityPrice] {
    try await SecurityPricesAPIClient(transport: transport).fetchAll(securityID: securityID, from: start)
  }
}

// Bill edits, rules and the budget overview. Kept in one block of their own.
extension SureAPIClient: RulesClient, BudgetOverviewClient {
  func updateBill(id: UUID, _ changes: BillChanges) async throws -> Bill {
    try await RecurringTransactionsAPIClient(transport: transport).update(id: id, changes)
  }

  func deleteBill(id: UUID) async throws {
    try await RecurringTransactionsAPIClient(transport: transport).delete(id: id)
  }

  func fetchRules() async throws -> [TransactionRule] {
    try await RulesAPIClient(transport: transport).fetchAll()
  }

  func fetchRule(id: UUID) async throws -> TransactionRule {
    try await RulesAPIClient(transport: transport).fetch(id: id)
  }

  func fetchRuleRuns(ruleID: UUID?) async throws -> [TransactionRuleRun] {
    try await RulesAPIClient(transport: transport).fetchRuns(ruleID: ruleID)
  }

  func fetchRuleNames() async throws -> [UUID: String] {
    try await RuleNamesAPIClient(transport: transport).fetchAll()
  }

  func fetchBudgetOverview() async throws -> BudgetOverview? {
    try await BudgetsAPIClient(transport: transport).fetchCurrentBudgetOverview()
  }
}
