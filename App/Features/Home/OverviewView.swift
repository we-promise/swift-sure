import SwiftUI

/// The Home tab: the money you have, how this month is going, the latest
/// transactions and what Sure has flagged.
struct OverviewView: View {
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var showsAccounts = false
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  var spendingComparison: SpendingComparisonStore
  var refreshWalletAccess: () async -> Void
  var notificationManager: any InsightNotificationControlling
  var transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  /// Accounts has no tab of its own; Home is one of the two ways in.
  var accounts: AccountsView
  /// Wallet worked once and does not now.
  var walletProblem: WalletAccessCheck.Problem? = nil
  var stopUsingWallet: () -> Void = {}

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          header
          if let walletProblem {
            WalletAccessNotice(
              problem: walletProblem, stopUsingWallet: stopUsingWallet,
              reviewSync: { showsAccounts = true }
            )
          }
          content
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .titleInPage("Home")
      .toolbar {
        // Beside Refresh where the bar holds it; under the title elsewhere.
        if PageTitle.isInBar(sizeClass), let lastUpdated = data.lastUpdated {
          PlainToolbarItem(placement: .primaryAction) { UpdatedLabel(date: lastUpdated) }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Refresh", systemImage: "arrow.clockwise") {
            Task { await refresh() }
          }
          .disabled(data.state == .loading)
        }
      }
      .navigationDestination(isPresented: $showsAccounts) { accounts }
      .task {
        await refreshWalletAccess()
        await data.refreshIfNeeded()
      }
      .refreshable { await refresh() }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active {
          Task {
            await refreshWalletAccess()
            if spendingComparison.source == .wallet { await spendingComparison.refresh() }
          }
        }
      }
    }
  }

  private func refresh() async {
    await refreshWalletAccess()
    async let finance: () = data.refresh()
    async let spending: () = spendingComparison.refresh()
    _ = await (finance, spending)
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 2) {
      PageTitle("Home")
      if !PageTitle.isInBar(sizeClass), let lastUpdated = data.lastUpdated {
        UpdatedLabel(date: lastUpdated)
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch data.state {
    case .idle, .loading:
      LoadingLines(count: 4, label: "Loading your finances…")
        .cardSurface()
    case .failed where !hasSyncAccess:
      withoutSure { SureServerRow(hasSyncAccess: false) }
    case .needsConnection:
      withoutSure {
        SureServerRow(
          hasSyncAccess: hasSyncAccess,
          signedOutDetail: "Sign in to load your net worth, budget and insights."
        )
      }
    case .failed(let message):
      withoutSure { Notice(message, retry: { await data.refresh() }) }
    case .loaded:
      loaded
    }
  }

  /// What Home can still show with no Sure data: Wallet spending and the way
  /// in to Accounts, then how to get Sure back.
  @ViewBuilder
  private func withoutSure(@ViewBuilder _ sure: () -> some View) -> some View {
    if spendingComparison.source == .wallet { SpendingComparisonCard(store: spendingComparison) }
    accountsLink
    sure()
  }

  @ViewBuilder
  private var loaded: some View {
    if (data.accountsError != nil && !data.accounts.isEmpty)
        || (data.transactionsError != nil && !data.transactions.isEmpty) {
      Notice("Some data couldn’t be refreshed. Showing the last loaded values.", kind: .warning)
    }
    NetWorthCard(sheet: data.balanceSheet, isStale: data.balanceSheetError != nil)
    accountsLink
    SpendingComparisonCard(store: spendingComparison)
    MonthSummaryCard(data: data)
    latestTransactions
    InsightCard(
      insights: data.insights,
      isLoading: data.isLoadingInsights,
      errorMessage: data.insightError,
      notificationManager: notificationManager,
      acknowledgingIDs: data.acknowledgingInsightIDs,
      acknowledgmentError: data.insightAcknowledgmentError,
      acknowledge: { insight in Task { await data.acknowledgeInsight(insight) } }
    )
  }

  private var accountsLink: some View {
    NavigationLink {
      accounts
    } label: {
      DestinationRow(title: "Accounts", detail: "Balances and Apple Wallet", systemImage: "building.columns")
    }
    .buttonStyle(RowButtonStyle())
    .rowGroup()
  }

  /// The newest few transactions of the last week, and the way in to the rest.
  private var latestTransactions: some View {
    let transactions = data.recentActivityTransactions
    let isDownloaded = data.transactionsResource.metadata?.source == .cache
    return VStack(alignment: .leading, spacing: 8) {
      SectionHeading(title: "Latest transactions") {
        NavigationLink("See all") {
          TransactionsView(store: transactionHistoryStoreFactory.makeStore(for: .recentActivity))
        }
        .buttonStyle(.plain)
        .font(SureTheme.smallStrong)
        .foregroundStyle(SureTheme.text)
        .accessibilityHint("Shows activity from the last 7 days")
      }
      if transactions.isEmpty {
        Text(emptyTransactionsNote(isDownloaded: isDownloaded))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      } else {
        TransactionRows(
          transactions: Array(transactions.prefix(5)), siblings: data.transactions, showsDate: true
        )
        if isDownloaded {
          Text("Downloaded earlier. Refresh to check for newer ones.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
        }
      }
    }
  }

  private func emptyTransactionsNote(isDownloaded: Bool) -> LocalizedStringKey {
    if data.transactionsError != nil { return "Latest transactions are unavailable right now." }
    return isDownloaded ? "No downloaded transactions in the last 7 days." : "No transactions in the last 7 days."
  }
}
