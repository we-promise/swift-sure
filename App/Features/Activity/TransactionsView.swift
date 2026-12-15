import SwiftUI

struct TransactionsView: View {
  @State private var store: TransactionHistoryStore
  @State private var searchText = ""
  @State private var filter: TransactionFilter = .all
  @Environment(\.receiptStore) private var receipts
  @State private var isAdding = false
  @State private var reviewingReceipts = false
  @Environment(\.transactionEditing) private var editing
  /// The account this history belongs to, shown above the list with its balance.
  private var account: AccountsListing.Row?
  /// True at the top of a tab, where the screen names itself in the page.
  private var isRoot: Bool

  init(store: TransactionHistoryStore, account: AccountsListing.Row? = nil, isRoot: Bool = false) {
    _store = State(initialValue: store)
    self.account = account
    self.isRoot = isRoot
  }

  private var filteredTransactions: [FinanceTransaction] {
    store.transactions.filter { transaction in
      let matchesSearch = searchText.isEmpty || transaction.merchant.localizedCaseInsensitiveContains(searchText) || transaction.category.localizedCaseInsensitiveContains(searchText)
      let matchesFilter = switch filter {
      case .all: true
      case .income: transaction.kind == .income
      case .expenses: transaction.kind == .expense
      }
      return matchesSearch && matchesFilter
    }
  }

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: SureTheme.gap) {
        if isRoot {
          PageTitle(verbatim: store.scope.navigationTitle)
        }
        if let account { balanceCard(account) }
        heading
        if isRoot, store.isSureBacked, let receipts, receipts.reviewCount > 0 {
          Button { reviewingReceipts = true } label: {
            HStack(spacing: 12) {
              SureSymbol("receipt")
                .foregroundStyle(SureTheme.muted)
                .frame(width: 40, height: 40)
                .background(SureTheme.raised, in: .circle)
                .accessibilityHidden(true)
              Text(receipts.reviewCount == 1
                ? String(localized: "1 receipt ready to review")
                : String(localized: "\(receipts.reviewCount) receipts ready to review"))
                .font(SureTheme.bodyStrong)
                .foregroundStyle(SureTheme.text)
              Spacer()
              DisclosureChevron()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
          }
          .buttonStyle(RowButtonStyle())
          .rowGroup()
          .accessibilityIdentifier("review-receipts")
        }
        content
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .modifier(TransactionsTitle(title: store.scope.navigationTitle, isRoot: isRoot))
    .navigationDestination(isPresented: $reviewingReceipts) {
      if let receipts { ReceiptsView(store: receipts, filter: .review) }
    }
    .onChange(of: store.transactions) {
      if isRoot, store.isSureBacked, store.state == .loaded { receipts?.refreshMatches() }
    }
    .activityAddMenu(
      store: isRoot ? receipts : nil,
      newTransaction: editing != nil && store.isSureBacked ? { isAdding = true } : nil
    )
    .toolbar {
      if editing != nil, store.isSureBacked, !isRoot || receipts == nil {
        ToolbarItem(placement: .primaryAction) {
          Button("New transaction", systemImage: "plus") { isAdding = true }
        }
      }
      ToolbarItem(placement: .primaryAction) {
        Menu("Filter", systemImage: filter == .all
          ? "line.3.horizontal.decrease.circle"
          : "line.3.horizontal.decrease.circle.fill") {
          Picker("Show", selection: $filter) {
            ForEach(TransactionFilter.allCases) { option in
              Text(option.title).tag(option)
            }
          }
          .pickerStyle(.inline)
        }
        .accessibilityValue(Text(filter.title))
        .disabled(store.state != .loaded || store.transactions.isEmpty)
      }
    }
    .searchButton(text: $searchText, prompt: "Merchant or category")
    .sheet(isPresented: $isAdding) {
      if let editing {
        TransactionEditorView(store: editing, target: .new(accountID: store.scope.accountID))
      }
    }
    .task {
      if store.state == .idle {
        await store.load()
      }
    }
    .refreshable {
      await store.load()
    }
  }

  private func balanceCard(_ account: AccountsListing.Row) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(account.institution.isEmpty ? String(localized: "Balance") : account.institution)
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
      if let balance = account.balance {
        MoneyText(amount: FinanceFormatters.currency(balance))
      } else {
        Text("Balance unavailable")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
    .accessibilityElement(children: .combine)
  }

  private var heading: some View {
    HStack(alignment: .firstTextBaseline) {
      // The Activity tab is already named; a second heading says it twice.
      if !isRoot {
        Text("Transactions")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Spacer()
      }
      Text(store.state == .loaded ? "\(store.scope.periodLabel) · \(filteredTransactions.count)" : store.scope.periodLabel)
        .font(SureTheme.small)
        .monospacedDigit()
        .foregroundStyle(SureTheme.muted)
        .accessibilityLabel(store.state == .loaded
          ? "\(store.scope.periodLabel), \(transactionCountLabel)"
          : store.scope.periodLabel)
    }
    .padding(.horizontal, 4)
    .padding(.top, isRoot ? 0 : 8)
  }

  @ViewBuilder
  private var content: some View {
    switch store.state {
    case .idle, .loading:
      LoadingLines(count: 6, label: "Loading transactions…", style: .rows)
        .cardSurface()
    case .failed(let message):
      Notice(message, retry: { await store.load() })
    case .loaded where store.transactions.isEmpty:
      note(store.scope.emptyDescription)
    case .loaded where filteredTransactions.isEmpty:
      if searchText.isEmpty {
        note("\(filter.emptyTitle). Try a different filter for \(store.scope.periodLabel.lowercased()).")
      } else {
        note("Nothing matches “\(searchText)”.")
      }
    case .loaded:
      ForEach(TransactionDayGroup.groups(from: filteredTransactions)) { day in
        VStack(alignment: .leading, spacing: 8) {
          Text(FinanceFormatters.dayHeading(day.date))
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
          TransactionRows(transactions: day.transactions, siblings: store.transactions)
        }
      }
    }
  }

  private func note(_ text: String) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
  }

  private var transactionCountLabel: String {
    let count = filteredTransactions.count
    return count == 1 ? "1 transaction" : "\(count) transactions"
  }
}

private enum TransactionFilter: CaseIterable, Identifiable {
  case all
  case income
  case expenses

  var id: Self { self }

  var title: LocalizedStringResource {
    switch self {
    case .all: "All"
    case .income: "Income"
    case .expenses: "Expenses"
    }
  }

  var emptyTitle: String {
    switch self {
    case .all: String(localized: "No transactions")
    case .income: String(localized: "No income transactions")
    case .expenses: String(localized: "No expense transactions")
    }
  }
}

/// At the top of its tab the list names itself like any tab screen; pushed,
/// it takes the system's title.
private struct TransactionsTitle: ViewModifier {
  var title: String
  var isRoot: Bool

  func body(content: Content) -> some View {
    if isRoot {
      content.titleInPage(verbatim: title)
    } else {
      content
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
  }
}
