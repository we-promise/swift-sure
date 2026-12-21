import SwiftUI

/// The Home tab: the money you have, how this month is going, the latest
/// transactions and what Sure has flagged.
struct OverviewView: View {
  @Environment(\.scenePhase) private var scenePhase
  @State private var insightID: String?
  @State private var showsAccounts = false
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  var spendingComparison: SpendingComparisonStore
  var refreshWalletAccess: () async -> Void
  var notificationManager: any InsightNotificationControlling
  var transactionHistoryStoreFactory: TransactionHistoryStoreFactory
  /// Accounts has no tab of its own. Home opens it only from the Wallet notice.
  var accounts: AccountsView
  /// Wallet worked once and does not now.
  var walletProblem: WalletAccessCheck.Problem? = nil
  var stopUsingWallet: () -> Void = {}

  var body: some View {
    NavigationStack {
      AdaptivePage { columns in
        ScrollView {
          VStack(alignment: .leading, spacing: SureTheme.gap) {
            header
            if let walletProblem {
              WalletAccessNotice(
                problem: walletProblem, stopUsingWallet: stopUsingWallet,
                reviewSync: { showsAccounts = true }
              )
            }
            content(columns)
          }
          .frame(maxWidth: columns.pageWidth - 2 * SureTheme.margin, alignment: .leading)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, SureTheme.margin)
          .padding(.bottom, SureTheme.gap)
        }
      }
      .titleInPage("Home")
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          PrivacyModeButton()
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

  // How fresh the data is lives in the app's sync capsule, not on the page.
  private var header: some View {
    PageTitle("Home")
  }

  @ViewBuilder
  private func content(_ columns: PageColumns) -> some View {
    switch data.state {
    case .idle, .loading:
      dashboard(columns, loading: true)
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
      dashboard(columns, loading: false)
    }
  }

  /// What Home can still show with no Sure data: Wallet spending, then how
  /// to get Sure back.
  @ViewBuilder
  private func withoutSure(@ViewBuilder _ sure: () -> some View) -> some View {
    if spendingComparison.source == .wallet { SpendingComparisonCard(store: spendingComparison) }
    sure()
  }

  @ViewBuilder
  private func dashboard(_ columns: PageColumns, loading: Bool) -> some View {
    let recent = Array(data.recentActivityTransactions.prefix(columns.isSplit ? 10 : 5))
    let waitingForMonth = loading || (data.isLoadingReportingPeriod && data.currentSummary == nil)
    if columns.isSplit {
      let sparse = !loading && data.transactionsResource.hasValue && recent.count <= 6
      DashboardPair(summaryWidth: columns.summaryWidth, sparse: sparse,
        chartVisible: !loading && spendingComparison.showsChart) {
        balances(loading: loading)
        VStack(spacing: SureTheme.gap) {
          if sparse {
            latestTransactions(recent, split: true)
              .fixedSize(horizontal: false, vertical: true)
            month(loading: waitingForMonth)
            insights(paged: true)
          } else {
            fittedTransactions(recent, loading: loading)
          }
        }
      }
      if !sparse {
        Grid(alignment: .topLeading, horizontalSpacing: SureTheme.gap, verticalSpacing: SureTheme.gap) {
          GridRow {
            month(loading: waitingForMonth)
              .frame(width: columns.summaryWidth)
            if loading {
              LoadingLines(count: 6, label: "Loading insights…")
                .frame(maxHeight: .infinity, alignment: .top)
                .cardSurface()
            } else {
              insights(paged: true)
            }
          }
        }
      }
    } else {
      balances(loading: loading)
      month(loading: waitingForMonth)
    }
    cashFlow(loading: waitingForMonth)
    if !columns.isSplit {
      if loading || (data.transactionsResource.isLoading && !data.transactionsResource.hasValue) {
        LoadingRowGroup(count: 5, label: "Loading transactions…")
      } else {
        latestTransactions(recent, split: false)
      }
      if !loading { insights(paged: false) }
    }
  }

  /// Try complete prefixes in descending order. Only the chosen list is interactive.
  private func fittedTransactions(_ recent: [FinanceTransaction], loading: Bool) -> some View {
    let pending = loading || (data.transactionsResource.isLoading && !data.transactionsResource.hasValue)
    let maximum = pending ? 10 : max(6, recent.count)
    return ViewThatFits(in: .vertical) {
      ForEach((6...maximum).reversed(), id: \.self) { count in
        if pending {
          LoadingRowGroup(count: count, label: "Loading transactions…")
        } else {
          latestTransactions(Array(recent.prefix(count)), split: true)
        }
      }
    }
    .background(SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
  }

  @ViewBuilder
  private func netWorth(loading: Bool) -> some View {
    if loading || (data.balanceSheetResource.isLoading && !data.balanceSheetResource.hasValue) {
      LoadingLines(count: 6, label: "Loading your finances…").cardSurface()
    } else {
      NetWorthCard(sheet: data.balanceSheet)
    }
  }

  private func balances(loading: Bool) -> some View {
    VStack(alignment: .leading, spacing: SureTheme.gap) {
      netWorth(loading: loading).fixedSize(horizontal: false, vertical: true)
      if loading {
        LoadingLines(count: 5, label: "Loading spending comparison…", style: .chart)
          .frame(maxHeight: .infinity, alignment: .top)
          .cardSurface()
      } else {
        SpendingComparisonCard(store: spendingComparison)
      }
    }
  }

  @ViewBuilder
  private func month(loading: Bool) -> some View {
    if loading {
      LoadingLines(count: 6, label: "Loading month…")
        .frame(maxHeight: .infinity, alignment: .top)
        .cardSurface()
    } else {
      MonthSummaryCard(data: data)
    }
  }

  @ViewBuilder
  private func cashFlow(loading: Bool) -> some View {
    if loading {
      LoadingLines(count: 1, label: "Loading cash flow…", style: .chart).cardSurface()
    } else {
      CashFlowCard(data: data)
    }
  }

  private func insights(paged: Bool) -> some View {
    InsightCard(
      page: paged ? $insightID : nil,
      insights: data.insights,
      isLoading: data.isLoadingInsights,
      errorMessage: data.insightError,
      notificationManager: notificationManager,
      acknowledgingIDs: data.acknowledgingInsightIDs,
      acknowledgmentError: data.insightAcknowledgmentError,
      acknowledge: { insight in Task { await data.acknowledgeInsight(insight) } }
    )
  }

  /// The newest few transactions of the last week, and the way in to the rest.
  private func latestTransactions(_ transactions: [FinanceTransaction], split: Bool) -> some View {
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
      .padding(.horizontal, split ? SureTheme.margin : 0)
      .padding(.top, split ? 8 : 0)
      if transactions.isEmpty {
        Text(emptyTransactionsNote(isDownloaded: isDownloaded))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      } else {
        TransactionRows(
          transactions: transactions, siblings: data.transactions, showsDate: true, flexibleInsets: split
        )
      }
    }
    .background(split ? SureTheme.surface : Color.clear, in: .rect(cornerRadius: SureTheme.cardRadius))
  }

  private func emptyTransactionsNote(isDownloaded: Bool) -> LocalizedStringKey {
    if data.transactionsError != nil { return "Latest transactions are unavailable right now." }
    return isDownloaded ? "No downloaded transactions in the last 7 days." : "No transactions in the last 7 days."
  }
}

/// Measure the summary first. Allow the chart to grow by one standard row
/// so a nearly fitting transaction stays whole. The list chooses its prefix.
private struct DashboardPair: Layout {
  let summaryWidth: CGFloat
  let sparse: Bool
  let chartVisible: Bool

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? summaryWidth * 2 + SureTheme.gap
    let left = ProposedViewSize(width: summaryWidth, height: nil)
    let ideal = subviews[0].sizeThatFits(left).height
    let list = ProposedViewSize(width: max(0, width - summaryWidth - SureTheme.gap),
      height: sparse ? nil : ideal + TransactionRow.minimumHeight)
    let rows = subviews[1].sizeThatFits(list).height
    let allowance = chartVisible ? SpendingComparisonChart.heightAllowance : 0
    return CGSize(width: width, height: max(ideal - allowance, rows))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews[0].place(at: bounds.origin, anchor: .topLeading,
      proposal: ProposedViewSize(width: summaryWidth, height: bounds.height))
    let offset = summaryWidth + SureTheme.gap
    subviews[1].place(at: CGPoint(x: bounds.minX + offset, y: bounds.minY), anchor: .topLeading,
      proposal: ProposedViewSize(width: max(0, bounds.width - offset), height: bounds.height))
  }
}
