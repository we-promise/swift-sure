import SwiftUI

/// Adds a bill Sure has not spotted by itself: a name, the usual amount, the
/// day of the month and the account it is paid from.
struct BillEditorView: View {
  var store: BillsStore

  @Environment(\.dismiss) private var dismiss
  @State private var name = ""
  @State private var amountText = ""
  @State private var day = 1
  @State private var accountID: UUID?
  @State private var autopay = false
  @State private var isWorking = false
  @State private var errorMessage: String?

  private var account: FinanceAccount? { store.accounts.first { $0.id == accountID } }
  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  private var canSave: Bool {
    !trimmedName.isEmpty && AmountParser.parse(amountText) != nil && account != nil && !isWorking
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          fields
          Text("It repeats every month. Sure marks it paid when a payment of about this amount leaves the account near that day.")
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
      .navigationTitle("New bill")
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

  private func save() {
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
