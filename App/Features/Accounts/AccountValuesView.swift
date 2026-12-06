import SwiftUI

/// One Sure account over time: its balance day by day, and the values
/// recorded for it, which can be added to and corrected.
struct AccountValuesView: View {
  @State private var store: AccountValuesStore
  @State private var editing: EditorTarget?

  init(store: AccountValuesStore) {
    _store = State(initialValue: store)
  }

  private enum EditorTarget: Identifiable {
    case new
    case existing(AccountValuation)

    var id: String {
      switch self {
      case .new: "new"
      case .existing(let valuation): valuation.id.uuidString
      }
    }
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        SectionHeading("Balance")
        Picker("Period", selection: Binding(
          get: { store.range },
          set: { range in Task { await store.select(range) } }
        )) {
          ForEach(AccountValuesStore.Range.allCases) { range in
            Text(Self.title(for: range)).tag(range)
          }
        }
        .pickerStyle(.segmented)
        balance
        SectionHeading("Recorded values")
        valuations
        Text(store.account.isLiability
          ? LocalizedStringKey("A recorded value sets what this account owes from that day. Sure then works the balance out again, which can take a moment.")
          : LocalizedStringKey("A recorded value sets this account’s balance from that day. Sure then works the balance out again, which can take a moment."))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle(store.account.name)
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("New value", systemImage: "plus") { editing = .new }
      }
    }
    .sheet(item: $editing) { target in
      switch target {
      case .new: AccountValuationEditorView(store: store, existing: nil)
      case .existing(let valuation): AccountValuationEditorView(store: store, existing: valuation)
      }
    }
    .task {
      if store.balances == .idle, store.valuations == .idle { await store.load() }
    }
    .refreshable { await store.load() }
  }

  private static func title(for range: AccountValuesStore.Range) -> LocalizedStringKey {
    switch range {
    case .month: "30 days"
    case .quarter: "90 days"
    case .year: "1 year"
    }
  }

  // MARK: Balance

  @ViewBuilder
  private var balance: some View {
    switch store.balances {
    case .idle, .loading:
      LoadingLines(count: 4, label: "Loading balance history…")
        .cardSurface()
    case .failed(let message):
      Notice(message, retry: { await store.loadBalances() })
    case .loaded(let points):
      if let summary = store.summary {
        balanceCard(points, summary)
      } else {
        note("Sure has no balance history for this period.")
      }
    }
  }

  private func balanceCard(_ points: [AccountBalancePoint], _ summary: AccountValuesStore.BalanceSummary) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text("On \(FinanceFormatters.fullDate(summary.latest.date))")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
        MoneyText(amount: FinanceFormatters.currency(summary.latest.balance))
        Text(Self.changeLine(summary))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .amountPrivacy()
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      AccountBalanceChart(points: points)
        .accessibilityLabel("Balance from \(FinanceFormatters.fullDate(summary.first.date)) to \(FinanceFormatters.fullDate(summary.latest.date))")
        .accessibilityValue(Self.changeLine(summary))
      RowRule()
      FigureRow(label: "Highest", value: FinanceFormatters.currency(summary.highest))
      FigureRow(label: "Lowest", value: FinanceFormatters.currency(summary.lowest))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  /// "Up $120.00 since Sep 6, 2026".
  static func changeLine(_ summary: AccountValuesStore.BalanceSummary) -> String {
    let since = FinanceFormatters.fullDate(summary.first.date)
    guard let change = summary.change, change.minorUnits != 0, let size = change.magnitude else {
      return String(localized: "No change since \(since)")
    }
    let amount = FinanceFormatters.currency(size)
    return change.minorUnits > 0
      ? String(localized: "Up \(amount) since \(since)")
      : String(localized: "Down \(amount) since \(since)")
  }

  // MARK: Recorded values

  @ViewBuilder
  private var valuations: some View {
    switch store.valuations {
    case .idle, .loading:
      LoadingLines(count: 3, label: "Loading recorded values…", style: .rows)
        .cardSurface()
    case .failed(let message):
      Notice(message, retry: { await store.loadValuations() })
    case .loaded(let list) where list.isEmpty:
      note("No values recorded yet. Add one with the plus.")
    case .loaded(let list):
      VStack(spacing: 0) {
        ForEach(Array(list.enumerated()), id: \.element.id) { index, valuation in
          if index > 0 { RowRule(inset: .text) }
          Button {
            editing = .existing(valuation)
          } label: {
            row(valuation)
          }
          .buttonStyle(RowButtonStyle())
          .accessibilityHint("Corrects this value")
        }
      }
      .rowGroup()
    }
  }

  private func row(_ valuation: AccountValuation) -> some View {
    HStack(spacing: 12) {
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(FinanceFormatters.fullDate(valuation.date))
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          if let notes = valuation.notes {
            Text(notes)
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .lineLimit(2)
              .multilineTextAlignment(.leading)
          }
        }
      } amount: {
        Text(valuation.displayAmount)
          .font(SureTheme.bodyStrong)
          .monospacedDigit()
          .foregroundStyle(SureTheme.text)
      }
      DisclosureChevron()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 56)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
  }
}
