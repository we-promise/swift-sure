import SwiftUI

/// One bill: what it is, where it stands this month, and the ways to change
/// it: track or stop tracking, edit, delete.
struct BillDetailView: View {
  var store: BillsStore
  /// The bill as it was when the row was tapped.
  var opened: Bill
  /// Where it stood this month then. Nil for suggestions and other schedules.
  var openedStatus: BillStatus?

  @Environment(\.dismiss) private var dismiss
  @State private var confirmingStop = false
  @State private var confirmingDelete = false
  @State private var isEditing = false

  init(store: BillsStore, bill: Bill, status: BillStatus?) {
    self.store = store
    opened = bill
    openedStatus = status
  }

  /// The store's copy, so an edit shows without leaving the screen.
  private var bill: Bill { store.bill(opened.id) ?? opened }
  private var status: BillStatus? { store.status(opened.id) ?? openedStatus }

  private var isChanging: Bool { store.changing.contains(bill.id) }

  private var facts: [FigureFact] {
    var rows: [FigureFact] = []
    if bill.isMonthly {
      rows.append(FigureFact("Repeats", bill.monthlyLine))
    } else {
      rows.append(FigureFact("Next expected", FinanceFormatters.longDate(bill.nextExpectedDate)))
    }
    if let account = bill.accountName {
      rows.append(FigureFact(bill.isIncome ? "Arrives in" : "Paid from", account))
    }
    if !bill.isIncome {
      rows.append(FigureFact("Autopay", bill.autopay ? String(localized: "On") : String(localized: "Off")))
    }
    if bill.amountRange.lowerBound != bill.amountRange.upperBound {
      let low = FinanceFormatters.currency(Money(minorUnits: bill.amountRange.lowerBound, currency: bill.amount.currency))
      let high = FinanceFormatters.currency(Money(minorUnits: bill.amountRange.upperBound, currency: bill.amount.currency))
      rows.append(FigureFact("Usually", String(localized: "\(low) to \(high)"), isAmount: true))
    }
    if bill.occurrenceCount > 0 {
      rows.append(FigureFact("Seen", bill.occurrenceCount == 1 ? String(localized: "Once") : String(localized: "\(bill.occurrenceCount) times")))
    }
    return rows
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        if let url = bill.paymentLink(for: status) {
          Link(destination: url) {
            Label("Pay on the biller’s site", systemImage: "arrow.up.right")
              .fixedSize(horizontal: false, vertical: true)
              .padding(.horizontal, 12)
          }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        }
        VStack(spacing: 14) {
          ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
            if index > 0 { RowRule() }
            FigureRow(label: fact.label, value: fact.value, isAmount: fact.isAmount)
          }
        }
        .cardSurface()
        if let notes = bill.notes {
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
        if case .paid(let payment) = status?.state {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("This month’s payment")
            TransactionRows(transactions: [payment], siblings: [payment], showsDate: true)
          }
        }
        if let error = store.actionError { Notice(error) }
        action
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle(bill.isIncome ? "Money in" : "Bill")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if bill.status != .suggested {
        ToolbarItem(placement: .primaryAction) {
          Button("Edit", systemImage: "pencil") { isEditing = true }
            .disabled(isChanging)
        }
      }
    }
    .sheet(isPresented: $isEditing) {
      BillEditorView(store: store, editing: bill)
    }
    .sheet(isPresented: $confirmingDelete) {
      ConfirmSheet(
        title: "Delete \(bill.name)?",
        message: "It is removed from Sure and from your bills. Your transactions are not changed.",
        action: "Delete bill"
      ) {
        Task {
          if await store.delete(bill) { dismiss() }
        }
      }
    }
    .sheet(isPresented: $confirmingStop) {
      ConfirmSheet(
        title: "Stop tracking \(bill.name)?",
        message: "It leaves your bills. Your transactions are not changed.",
        action: "Stop tracking"
      ) {
        Task {
          if await store.setTracked(false, bill) { dismiss() }
        }
      }
    }
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        LetterTile(name: bill.name, tint: Tint(name: bill.name))
        VStack(alignment: .leading, spacing: 2) {
          Text(bill.name)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
          Text(bill.status == .suggested ? String(localized: "Suggested by Sure") : bill.kindLabel)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      MoneyText(amount: bill.displayAmount, color: bill.isIncome ? SureTheme.positive : SureTheme.text)
        .accessibilityLabel("Expected amount, \(bill.displayAmount)")
      if let status {
        Text(status.line)
          .font(SureTheme.small)
          .foregroundStyle(status.isLate ? SureTheme.warning : SureTheme.muted)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  @ViewBuilder
  private var action: some View {
    if bill.status == .suggested {
      Button(isChanging ? "Tracking…" : "Track this bill") {
        Task {
          if await store.setTracked(true, bill) { dismiss() }
        }
      }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
      .disabled(isChanging)
    } else if bill.status == .active {
      Button("Stop tracking") {
        confirmingStop = true
      }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.negative))
      .disabled(isChanging)
    }
    if bill.status != .suggested {
      Button("Delete bill") {
        confirmingDelete = true
      }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.negative))
      .disabled(isChanging)
      .accessibilityHint("Asks before deleting")
    }
  }
}
