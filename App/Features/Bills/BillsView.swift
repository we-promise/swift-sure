import SwiftUI

/// Every bill this month: what is still to pay, what is paid, and the
/// repeating payments Sure has spotted but nobody has confirmed.
struct BillsView: View {
  @Environment(\.billsStore) private var store
  var hasSyncAccess: Bool
  @State private var isAdding = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          if let error = store.actionError { Notice(error) }
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 5, label: "Loading bills…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let snapshot):
            content(snapshot, store: store)
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to see your bills and what is due.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Bills")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if store != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("New bill", systemImage: "plus") { isAdding = true }
        }
      }
    }
    .sheet(isPresented: $isAdding) {
      if let store { BillEditorView(store: store) }
    }
    .task {
      if store?.state == .idle { await store?.load() }
    }
    .refreshable { await store?.load() }
  }

  @ViewBuilder
  private func content(_ snapshot: BillsStore.Snapshot, store: BillsStore) -> some View {
    if snapshot.isEmpty {
      note(snapshot.suggestions.isEmpty
        ? "No bills yet. Add one with the plus. Sure also suggests payments it sees repeat."
        : "No bills yet. Add one with the plus, or track the repeating payments Sure has spotted.")
    } else if !snapshot.outgoing.isEmpty {
      summary(snapshot)
    }
    section("Coming up", snapshot.unpaid, store: store)
    section("Paid", snapshot.paid, store: store)
    section("Money coming in", snapshot.incoming, store: store)
    if !snapshot.others.isEmpty {
      SectionHeading("On another schedule")
      rows(snapshot.others) { bill in
        NavigationLink {
          BillDetailView(store: store, bill: bill, status: nil)
        } label: {
          BillRow(bill: bill, line: String(localized: "Next expected \(FinanceFormatters.monthAndDay(bill.nextExpectedDate))"))
        }
      }
    }
    if !snapshot.suggestions.isEmpty {
      NavigationLink {
        BillSuggestionsView(store: store)
      } label: {
        HStack {
          Text("\(snapshot.suggestions.count) more that Sure has spotted")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Spacer(minLength: 8)
          DisclosureChevron()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .contentShape(.rect)
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
      .padding(.top, 8)
      .accessibilityHint("Shows repeating payments you can track")
    }
  }

  private func summary(_ snapshot: BillsStore.Snapshot) -> some View {
    let month = Date.now.formatted(.dateTime.month(.wide))
    return VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Still to pay in \(month)")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
        if let total = BillsStore.Snapshot.total(snapshot.unpaid) {
          MoneyText(amount: total)
        } else if snapshot.unpaid.isEmpty {
          Text("Every bill is paid")
            .font(SureTheme.section)
            .foregroundStyle(SureTheme.text)
        } else {
          Text("Total unavailable")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
      }
      VStack(spacing: 12) {
        if let paid = BillsStore.Snapshot.total(snapshot.paid) {
          FigureRow(label: "Paid so far", value: paid)
        }
        if let whole = BillsStore.Snapshot.total(snapshot.outgoing) {
          FigureRow(label: "Whole month", value: whole)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  @ViewBuilder
  private func section(_ title: LocalizedStringKey, _ statuses: [BillStatus], store: BillsStore) -> some View {
    if !statuses.isEmpty {
      SectionHeading(title)
      rows(statuses) { status in
        NavigationLink {
          BillDetailView(store: store, bill: status.bill, status: status)
        } label: {
          BillRow(status: status)
        }
      }
    }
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

extension EnvironmentValues {
  /// Nil while no Sure server is connected: bills come from Sure.
  @Entry var billsStore: BillsStore? = nil
}
