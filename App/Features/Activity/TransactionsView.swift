import SwiftUI

struct TransactionsView: View {
  @State private var store: TransactionHistoryStore
  @State private var searchText = ""
  @State private var filter: TransactionFilter = .all
  @Environment(\.receiptStore) private var receipts
  @State private var selectedID: UUID?
  @State private var pushed: Detail?

  // A successful edit can move the row outside the downloaded date range.
  private struct Detail: Hashable {
    let snapshot: FinanceTransaction

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.snapshot.id == rhs.snapshot.id }
    func hash(into hasher: inout Hasher) { hasher.combine(snapshot.id) }
  }
  @State private var visibleDay: LocalDate?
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
    let matches = filteredTransactions
    AdaptivePage { columns in
      let selected = columns.isSplit ? matches.first(where: { $0.id == selectedID }) ?? matches.first : nil
      let loading = store.state == .idle || store.state == .loading
      let split = columns.isSplit && (loading || selected != nil)
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if columns.isSplit {
          HStack(alignment: .firstTextBaseline) {
            if isRoot {
              PageTitle(verbatim: store.scope.navigationTitle)
              Spacer()
            }
            heading(count: matches.count)
          }
          .padding(.horizontal, SureTheme.margin)
        }
        HStack(alignment: .top, spacing: SureTheme.gap) {
          history(matches, selected: selected, wide: columns.isSplit)
            .frame(width: split ? columns.summaryWidth : nil)
          if let selected {
            TransactionDetailView(transaction: selected, siblings: store.transactions, embedded: true)
              .id(selected.id)
          } else if split {
            VStack(spacing: SureTheme.gap) {
              LoadingLines(count: 3, label: "Loading transaction…").cardSurface()
              LoadingLines(count: 7, label: "Loading details…").cardSurface()
            }
          }
        }
        .padding(.horizontal, SureTheme.margin)
      }
      .frame(maxWidth: columns.pageWidth)
      .onChange(of: selected?.id, initial: true) { _, displayedID in
        if columns.isSplit { selectedID = displayedID }
      }
      .onChange(of: columns.isSplit) { _, wide in
        if !wide, let row = matches.first(where: { $0.id == selectedID }) {
          pushed = Detail(snapshot: row)
          selectedID = nil
        }
      }
    }
    .navigationDestination(item: $pushed) { detail in
      let id = detail.snapshot.id
      let transaction = store.transactions.first(where: { $0.id == id }) ?? detail.snapshot
      // Only the top of the navigation stack receives new geometry while folded.
      AdaptivePage { columns in
        TransactionDetailView(transaction: transaction, siblings: store.transactions)
          .onChange(of: columns.isSplit, initial: true) { _, wide in
            if wide {
              selectedID = id
              pushed = nil
            }
          }
      }
    }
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

  private func history(_ matches: [FinanceTransaction], selected: FinanceTransaction?, wide: Bool) -> some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: SureTheme.gap) {
        if isRoot && !wide {
          PageTitle(verbatim: store.scope.navigationTitle)
        }
        if let account { balanceCard(account) }
        if !wide { heading(count: matches.count) }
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
        content(matches, selected: selected)
      }
      .scrollTargetLayout()
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.bottom, SureTheme.gap)
    }
    .scrollPosition(id: $visibleDay)
    .screenBackground()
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

  private func heading(count: Int) -> some View {
    HStack(alignment: .firstTextBaseline) {
      // The Activity tab is already named; a second heading says it twice.
      if !isRoot {
        Text("Transactions")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Spacer()
      }
      Text(store.state == .loaded ? "\(store.scope.periodLabel) · \(count)" : store.scope.periodLabel)
        .font(SureTheme.small)
        .monospacedDigit()
        .foregroundStyle(SureTheme.muted)
        .accessibilityLabel(store.state == .loaded
          ? "\(store.scope.periodLabel), \(transactionCountLabel(count))"
          : store.scope.periodLabel)
    }
    .padding(.horizontal, 4)
    .padding(.top, isRoot ? 0 : 8)
  }

  @ViewBuilder
  private func content(_ matches: [FinanceTransaction], selected: FinanceTransaction?) -> some View {
    switch store.state {
    case .idle, .loading:
      LoadingRowGroup(count: 7, label: "Loading transactions…")
    case .failed(let message):
      Notice(message, retry: { await store.load() })
    case .loaded where store.transactions.isEmpty:
      note(store.scope.emptyDescription)
    case .loaded where matches.isEmpty:
      if searchText.isEmpty {
        note("\(filter.emptyTitle). Try a different filter for \(store.scope.periodLabel.lowercased()).")
      } else {
        note("Nothing matches “\(searchText)”.")
      }
    case .loaded:
      ForEach(TransactionDayGroup.groups(from: matches)) { day in
        VStack(alignment: .leading, spacing: 8) {
          Text(FinanceFormatters.dayHeading(day.date))
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, selected == nil ? 4 : SureTheme.margin)
            .padding(.top, selected == nil ? 0 : SureTheme.cardPadding)
            .accessibilityAddTraits(.isHeader)
          TransactionRows(
            transactions: day.transactions, siblings: store.transactions, selectedID: selected?.id,
            select: { row in
              if selected == nil { pushed = Detail(snapshot: row) } else { selectedID = row.id }
            }
          )
        }
        .background(selected == nil ? Color.clear : SureTheme.surface, in: .rect(cornerRadius: SureTheme.cardRadius))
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

  private func transactionCountLabel(_ count: Int) -> String {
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
