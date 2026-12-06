import SwiftUI

/// One trade: what it was, with the ways to edit and delete it.
struct TradeDetailView: View {
  var store: InvestmentsStore
  /// The trade as it was when the row was opened.
  var trade: Trade

  @Environment(\.dismiss) private var dismiss
  @State private var isEditing = false
  @State private var confirmingDelete = false

  /// The list follows every edit, so the screen reads from it.
  private var current: Trade { store.trade(id: trade.id) ?? trade }
  private var isChanging: Bool { store.changing.contains(trade.id) }
  private var title: String { current.security?.name ?? current.security?.ticker ?? current.name }

  private var facts: [FigureFact] {
    let trade = current
    var rows: [FigureFact] = []
    if let kind = trade.activityLabel ?? trade.side?.label { rows.append(FigureFact("Kind", kind)) }
    rows.append(FigureFact("Shares", abs(trade.quantity).shareCount))
    rows.append(FigureFact("Price", trade.price, isAmount: true))
    rows.append(FigureFact("Date", FinanceFormatters.longDate(trade.date)))
    rows.append(FigureFact("Account", trade.accountName))
    if let category = trade.categoryName { rows.append(FigureFact("Category", category)) }
    return rows
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        VStack(spacing: 14) {
          ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
            if index > 0 { RowRule() }
            FigureRow(label: fact.label, value: fact.value, isAmount: fact.isAmount)
          }
        }
        .cardSurface()
        if let notes = current.notes {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Notes")
            Text(notes)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .cardSurface()
          }
        }
        if let error = store.actionError { Notice(error) }
        Button(isChanging ? "Deleting…" : "Delete trade") { confirmingDelete = true }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.negative))
          .disabled(isChanging)
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Trade")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Edit", systemImage: "pencil") { isEditing = true }
          .disabled(isChanging)
      }
    }
    .sheet(isPresented: $isEditing) {
      TradeEditorView(store: store, target: .existing(current))
    }
    .sheet(isPresented: $confirmingDelete) {
      ConfirmSheet(
        title: "Delete this trade?",
        message: "It is removed from your Sure server and can’t be brought back. Sure works out the holdings again.",
        action: "Delete trade"
      ) {
        Task {
          if await store.delete(current) { dismiss() }
        }
      }
    }
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        LetterTile(name: title, tint: Tint(name: title))
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
          Text(current.line)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      MoneyText(amount: current.amount)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }
}
