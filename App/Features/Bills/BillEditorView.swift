import SwiftUI

/// Adds a bill Sure has not spotted by itself: a name, the usual amount, the
/// day of the month and the account it is paid from. Given a bill, it changes
/// what Sure lets a client change: the day, autopay, the biller link and notes.
struct BillEditorView: View {
  var store: BillsStore
  /// The bill being changed. Nil adds a new one.
  var editing: Bill?

  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var amountText = ""
  @State private var day = 1
  @State private var accountID: UUID?
  @State private var autopay = false
  @State private var paymentLink = ""
  @State private var notes = ""
  @State private var isWorking = false
  @State private var errorMessage: String?

  init(store: BillsStore, editing: Bill? = nil) {
    self.store = store
    self.editing = editing
    if let editing {
      _day = State(initialValue: editing.expectedDayOfMonth)
      _autopay = State(initialValue: editing.autopay)
      _paymentLink = State(initialValue: editing.paymentURL?.absoluteString ?? "")
      _notes = State(initialValue: editing.notes ?? "")
    }
  }

  private var account: FinanceAccount? { store.accounts.first { $0.id == accountID } }
  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  private var canSave: Bool {
    if editing != nil { return !isWorking }
    return !trimmedName.isEmpty && AmountParser.parse(amountText) != nil && account != nil && !isWorking
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if let editing {
            editFields(editing)
          } else {
            fields
          }
          Text(footnote)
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
      .navigationTitle(editing == nil ? Text("New bill") : Text("Edit bill"))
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

  private var footnote: LocalizedStringKey {
    editing == nil
      ? "It repeats every month. Sure marks it paid when a payment of about this amount leaves the account near that day."
      : "Sure keeps the name, amount and account as they are. To change those, delete the bill and add it again."
  }

  private var fields: some View {
    VStack(spacing: 0) {
      FormRow("Name") {
        TextField("Who it is paid to", text: $name)
          .multilineTextAlignment(.trailing)
          .accessibilityIdentifier("bill-name-field")
      }
      RowRule(inset: .text)
      FormRow("Amount") {
        HStack(spacing: 6) {
          TextField("0.00", text: $amountText)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .accessibilityIdentifier("bill-amount-field")
          if let account {
            Text(account.balance.currency.rawValue).foregroundStyle(SureTheme.muted)
          }
        }
      }
      RowRule(inset: .text)
      FormRow("Day of the month") {
        Picker("Day of the month", selection: $day) {
          ForEach(1...31, id: \.self) { Text(String($0)).tag($0) }
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      RowRule(inset: .text)
      FormRow("Paid from") {
        Picker("Paid from", selection: $accountID) {
          if accountID == nil { Text("Choose").tag(UUID?.none) }
          ForEach(store.accounts) { account in
            Text(account.name).tag(UUID?.some(account.id))
          }
        }
        .labelsHidden()
        .tint(SureTheme.text)
      }
      RowRule(inset: .text)
      FormRow("Autopay") {
        Toggle("Autopay", isOn: $autopay)
          .labelsHidden()
      }
    }
    .font(SureTheme.body)
    .textFieldStyle(.plain)
    .rowGroup()
  }

  /// The lines of a bill that already exists. Its name and amount are shown
  /// but not offered for change: Sure's update takes neither.
  private func editFields(_ bill: Bill) -> some View {
    VStack(spacing: 0) {
      FormRow("Name") {
        Text(bill.name)
          .foregroundStyle(SureTheme.text)
          .lineLimit(1)
      }
      RowRule(inset: .text)
      FormRow("Amount") {
        Text(bill.displayAmount)
          .foregroundStyle(SureTheme.text)
          .monospacedDigit()
      }
      if bill.isMonthly {
        RowRule(inset: .text)
        FormRow("Day of the month") {
          Picker("Day of the month", selection: $day) {
            ForEach(1...31, id: \.self) { Text(String($0)).tag($0) }
          }
          .labelsHidden()
          .tint(SureTheme.text)
        }
      }
      if !bill.isIncome {
        RowRule(inset: .text)
        FormRow("Autopay") {
          Toggle("Autopay", isOn: $autopay)
            .labelsHidden()
        }
      }
      RowRule(inset: .text)
      FormRow("Payment link") {
        TextField("Where you pay it", text: $paymentLink)
          .multilineTextAlignment(.trailing)
          .autocorrectionDisabled()
          #if os(iOS)
          .keyboardType(.URL)
          .textInputAutocapitalization(.never)
          #endif
          .accessibilityIdentifier("bill-link-field")
      }
      RowRule(inset: .text)
      FormRow("Notes") {
        TextField("Optional", text: $notes, axis: .vertical)
          .multilineTextAlignment(.trailing)
          .lineLimit(1...4)
          .accessibilityIdentifier("bill-notes-field")
      }
    }
    .font(SureTheme.body)
    .textFieldStyle(.plain)
    .rowGroup()
  }

  private func save() {
    if let editing {
      errorMessage = nil
      isWorking = true
      Task {
        defer { isWorking = false }
        if let message = await store.update(
          editing, dayOfMonth: day, autopay: autopay, notes: notes, paymentLink: paymentLink
        ) {
          errorMessage = message
        } else {
          dismiss()
        }
      }
      return
    }
    guard let decimal = AmountParser.parse(amountText), let account else { return }
    let currency = account.balance.currency
    guard let amount = Money(decimalValue: decimal, currency: currency) else {
      errorMessage = String(localized: "That amount has more decimal places than \(currency.rawValue) uses.")
      return
    }
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      if let message = await store.add(
        name: trimmedName, amount: amount, dayOfMonth: day, accountID: account.id, autopay: autopay
      ) {
        errorMessage = message
      } else {
        dismiss()
      }
    }
  }
}
