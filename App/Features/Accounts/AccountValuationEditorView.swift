import SwiftUI

/// Records what a Sure account was worth on a date, or corrects a value
/// recorded earlier.
struct AccountValuationEditorView: View {
  var store: AccountValuesStore
  var existing: AccountValuation?

  @Environment(\.dismiss) private var dismiss
  @State private var amountText: String
  @State private var date: Date
  @State private var notes: String
  @State private var isWorking = false
  @State private var errorMessage: String?

  init(store: AccountValuesStore, existing: AccountValuation?) {
    self.store = store
    self.existing = existing
    // A value Sure sent only as formatted text is typed again, never guessed.
    _amountText = State(initialValue: existing?.amount.map { "\($0)" } ?? "")
    _date = State(initialValue: existing.flatMap { valuation in
      Calendar.current.date(from: DateComponents(
        year: valuation.date.year, month: valuation.date.month, day: valuation.date.day
      ))
    } ?? .now)
    _notes = State(initialValue: existing?.notes ?? "")
  }

  private var canSave: Bool {
    AccountValueAmountParser.parse(amountText) != nil && !isWorking
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          fields
          Text(explanation)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
          if let errorMessage { Notice(errorMessage) }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .scrollDismissesKeyboard(.interactively)
      .screenBackground()
      .navigationTitle(existing == nil ? "New value" : "Correct value")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(isWorking ? "Saving…" : "Save", action: save)
            .disabled(!canSave)
        }
      }
      .interactiveDismissDisabled(isWorking)
    }
  }

  private var amountLabel: LocalizedStringKey {
    store.account.isLiability ? "Amount owed" : "Value"
  }

  private var explanation: String {
    if let existing, existing.amount == nil {
      return String(localized: "Sure recorded \(existing.amountText) for \(store.account.name). Type the right amount to replace it.")
    }
    return store.account.isLiability
      ? String(localized: "What \(store.account.name) owed at the end of that day. Sure sets the balance to it.")
      : String(localized: "What \(store.account.name) held at the end of that day. Sure sets the balance to it.")
  }

  private var fields: some View {
    VStack(spacing: 0) {
      FormRow(amountLabel) {
        HStack(spacing: 6) {
          TextField("0.00", text: $amountText)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .accessibilityLabel(Text(amountLabel))
            .accessibilityIdentifier("valuation-amount-field")
          Text(store.account.currency.rawValue).foregroundStyle(SureTheme.muted)
        }
      }
      RowRule(inset: .text)
      FormRow("Date") {
        DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
          .labelsHidden()
      }
      RowRule(inset: .text)
      TextField("Notes", text: $notes, axis: .vertical)
        .lineLimit(1...5)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
    .font(SureTheme.body)
    .textFieldStyle(.plain)
    .rowGroup()
  }

  private func save() {
    guard let amount = AccountValueAmountParser.parse(amountText) else { return }
    let currency = store.account.currency
    guard Money(decimalValue: amount, currency: currency) != nil,
          let day = try? LocalDate(date, in: .current) else {
      errorMessage = String(localized: "That amount has more decimal places than \(currency.rawValue) uses.")
      return
    }
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      let draft = AccountValuationDraft(
        amount: amount, date: day, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
      )
      if let message = await store.save(draft, replacing: existing) {
        errorMessage = message
      } else {
        dismiss()
      }
    }
  }
}
