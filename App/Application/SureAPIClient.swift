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

  func createTransaction(_ draft: TransactionDraft, accountID: UUID) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).create(draft, accountID: accountID)
    )
  }

  func updateTransaction(id: UUID, _ draft: TransactionDraft) async throws -> FinanceTransaction {
    try FinancePresentationMapping.transaction(
      from: await TransactionsAPIClient(transport: transport).update(id: id, draft)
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
