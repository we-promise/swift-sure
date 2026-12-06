import SwiftUI

/// Holdings by account, then trades, for every account or for one.
struct InvestmentsListView: View {
  var store: InvestmentsStore
  var title: Text
  @State private var isAdding = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let error = store.actionError { Notice(error) }
        switch store.state {
        case .idle, .loading:
          LoadingLines(count: 5, label: "Loading investments…", style: .rows)
            .cardSurface()
        case .failed(let message):
          Notice(message, retry: { await store.load() })
        case .loaded(let snapshot):
          content(snapshot)
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle(title)
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("New trade", systemImage: "plus") { isAdding = true }
      }
    }
    .sheet(isPresented: $isAdding) {
      TradeEditorView(store: store, target: .new)
    }
    .task {
      if store.state == .idle { await store.load() }
    }
    .refreshable { await store.load() }
  }

  @ViewBuilder
  private func content(_ snapshot: InvestmentsStore.Snapshot) -> some View {
    if snapshot.isEmpty {
      note("Nothing here yet. Add a trade with the plus, or connect an investment account in Sure.")
    }
    ForEach(snapshot.groups) { group in
      holdings(group)
    }
    if !snapshot.trades.isEmpty {
      SectionHeading("Trades in the last year")
      rows(snapshot.trades) { trade in
        NavigationLink {
          TradeDetailView(store: store, trade: trade)
        } label: {
          TradeRow(trade: trade, showsAccount: store.accountID == nil)
        }
      }
    }
  }

  @ViewBuilder
  private func holdings(_ group: HoldingGroup) -> some View {
    if store.accountID == nil {
      SectionHeading(title: LocalizedStringKey(group.accountName)) {
        NavigationLink {
          InvestmentAccountView(parent: store, accountID: group.accountID, name: group.accountName)
        } label: {
          Text("Open")
            .font(SureTheme.smallStrong)
            .foregroundStyle(SureTheme.text)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(group.accountName)")
        .accessibilityHint("Shows this account’s holdings and trades")
      }
    } else {
      SectionHeading("Holdings")
    }
    rows(group.holdings) { holding in
      NavigationLink {
        HoldingDetailView(store: store, holding: holding)
      } label: {
        HoldingRow(holding: holding)
      }
    }
    Text("As of \(FinanceFormatters.longDate(group.date))")
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .padding(.horizontal, 4)
  }

  private func rows<Item: Identifiable, Row: View>(
    _ items: [Item], @ViewBuilder row: @escaping (Item) -> Row
  ) -> some View {
    VStack(spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
        if index > 0 { RowRule(inset: .tile) }
        row(item)
      }
    }
    .buttonStyle(RowButtonStyle())
    .rowGroup()
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
  }
}
