import SwiftUI

/// Adds a transaction to a Sure account, or edits or deletes one.
struct TransactionEditorView: View {
  enum Target {
    /// A new transaction, starting on this account when there is one.
    case new(accountID: UUID?)
    case existing(FinanceTransaction)
  }

  enum Outcome {
    case saved(FinanceTransaction)
    case deleted
  }

  private let store: TransactionEditingStore
  private let existing: FinanceTransaction?
  /// Called once the server has taken the change, before the sheet closes.
  private let onDone: (Outcome) -> Void

  @Environment(\.dismiss) private var dismiss
  @AppStorage("lastTransactionAccountID") private var lastAccountID = ""
  @State private var accountID: UUID?
  @State private var name: String
  @State private var amountText: String
  @State private var isIncome: Bool
  @State private var date: Date
  @State private var categoryID: UUID?
  @State private var notes: String
  @State private var isWorking = false
  @State private var errorMessage: String?
  @State private var confirmingDelete = false

  init(store: TransactionEditingStore, target: Target, onDone: @escaping (Outcome) -> Void = { _ in }) {
    self.store = store
    self.onDone = onDone
    let existing: FinanceTransaction? = if case .existing(let transaction) = target { transaction } else { nil }
    self.existing = existing
    if case .new(let id) = target { _accountID = State(initialValue: id) }
    _name = State(initialValue: existing?.merchant ?? "")
    _amountText = State(initialValue: existing.map { "\($0.amount.decimalValue)" } ?? "")
    _isIncome = State(initialValue: existing?.kind == .income)
    _date = State(initialValue: existing.flatMap { transaction in
      Calendar.current.date(from: DateComponents(
        year: transaction.date.year, month: transaction.date.month, day: transaction.date.day
      ))
    } ?? .now)
    _categoryID = State(initialValue: existing?.detail.categoryID)
    _notes = State(initialValue: existing?.detail.notes ?? "")
  }

  private var currency: CurrencyCode? {
    existing?.amount.currency ?? store.accounts.first { $0.id == accountID }?.balance.currency
  }

  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  private var canSave: Bool {
    !trimmedName.isEmpty && AmountParser.parse(amountText) != nil && currency != nil && !isWorking
  }

  /// Every category, plus the one already set if the list could not be loaded.
  private var categories: [TransactionCategory] {
    var list = store.categories
    if let existing, let id = existing.detail.categoryID, !list.contains(where: { $0.id == id }) {
      list.append(TransactionCategory(id: id, name: existing.category))
    }
    return list
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          Picker("Type", selection: $isIncome) {
            Text("Expense").tag(false)
            Text("Income").tag(true)
          }
          .pickerStyle(.segmented)
          fields
          if let errorMessage { Notice(errorMessage) }
          if existing != nil {
            Button("Delete transaction") { confirmingDelete = true }
              .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.negative))
              .disabled(isWorking)
          }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .scrollDismissesKeyboard(.interactively)
      .screenBackground()
      .navigationTitle(existing == nil ? "New transaction" : "Edit transaction")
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
      .sheet(isPresented: $confirmingDelete) {
        ConfirmSheet(
          title: "Delete this transaction?",
          message: "It is removed from your Sure server and can’t be brought back.",
          action: "Delete transaction",
          confirm: delete
        )
      }
      .interactiveDismissDisabled(isWorking)
      .task {
        if store.categories.isEmpty { await store.loadCategories() }
      }
      .onAppear(perform: pickAccount)
    }
  }

  private var fields: some View {
    VStack(spacing: 0) {
      if existing == nil {
        field("Account") {
          Picker("Account", selection: $accountID) {
            if accountID == nil { Text("Choose").tag(UUID?.none) }
            ForEach(store.accounts) { account in
              Text(account.name).tag(UUID?.some(account.id))
            }
          }
          .labelsHidden()
          .tint(SureTheme.text)
        }
        RowRule(inset: .text)
      }
      field("Name") {
        TextField("Who it was with", text: $name)
          .multilineTextAlignment(.trailing)
          .accessibilityIdentifier("transaction-name-field")
      }
      RowRule(inset: .text)
      field("Amount") {
        HStack(spacing: 6) {
          TextField("0.00", text: $amountText)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .accessibilityIdentifier("transaction-amount-field")
          if let currency {
            Text(currency.rawValue).foregroundStyle(SureTheme.muted)
          }
        }
      }
      RowRule(inset: .text)
      field("Date") {
        DatePicker("Date", selection: $date, displayedComponents: .date)
          .labelsHidden()
      }
      RowRule(inset: .text)
      field("Category") {
        Picker("Category", selection: $categoryID) {
          Text("None").tag(UUID?.none)
          ForEach(categories) { category in
            Text(category.name).tag(UUID?.some(category.id))
          }
        }
        .labelsHidden()
        .tint(SureTheme.text)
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

  private func field(_ label: LocalizedStringKey, @ViewBuilder control: () -> some View) -> some View {
    HStack(spacing: 12) {
      Text(label)
        .foregroundStyle(SureTheme.muted)
      Spacer(minLength: 0)
      control()
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 56)
  }

  /// A new transaction opened away from an account starts on the one used last.
  private func pickAccount() {
    guard existing == nil, accountID == nil,
          let last = UUID(uuidString: lastAccountID),
          store.accounts.contains(where: { $0.id == last }) else { return }
    accountID = last
  }

  private func save() {
    guard let decimal = AmountParser.parse(amountText), let currency else { return }
    guard let amount = Money(decimalValue: decimal, currency: currency),
          let day = try? LocalDate(date, in: .current) else {
      errorMessage = String(localized: "That amount has more decimal places than \(currency.rawValue) uses.")
      return
    }
    let draft = TransactionDraft(
      name: trimmedName, amount: amount, classification: isIncome ? .income : .expense,
      date: day, categoryID: categoryID, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
    )
    run {
      if let existing {
        return .saved(try await store.update(id: existing.id, draft))
      }
      guard let accountID else { return nil }
      lastAccountID = accountID.uuidString
      return .saved(try await store.create(draft, accountID: accountID))
    }
  }

  private func delete() {
    guard let existing else { return }
    run {
      try await store.delete(id: existing.id)
      return .deleted
    }
  }

  private func run(_ action: @escaping () async throws -> Outcome?) {
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      do {
        guard let outcome = try await action() else { return }
        onDone(outcome)
        dismiss()
      } catch {
        let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
        if !failure.isCancellation { errorMessage = failure.message }
      }
    }
  }
}
