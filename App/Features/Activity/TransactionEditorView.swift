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
  private let checkActivity: () -> Void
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
  @State private var merchantID: UUID?
  @State private var tagIDs: Set<UUID>
  @State private var isNamingCategory = false
  @State private var isWorking = false
  @State private var errorMessage: String?
  @State private var confirmingDelete = false
  @State private var currencyMismatch: (saved: FinanceTransaction, requested: CurrencyCode)?
  @State private var pendingCreate: TransactionEditingStore.Submission?

  init(
    store: TransactionEditingStore, target: Target, checkActivity: @escaping () -> Void = {},
    onDone: @escaping (Outcome) -> Void = { _ in }
  ) {
    self.store = store
    self.checkActivity = checkActivity
    self.onDone = onDone
    let existing: FinanceTransaction? = if case .existing(let transaction) = target { transaction } else { nil }
    self.existing = existing
    if case .new(let id) = target { _accountID = State(initialValue: id) }
    _name = State(initialValue: existing?.merchant ?? "")
    _amountText = State(initialValue: existing.map { "\($0.editingAmount)" } ?? "")
    _isIncome = State(initialValue: existing?.kind == .income)
    _date = State(initialValue: existing.flatMap { transaction in
      Calendar.current.date(from: DateComponents(
        year: transaction.date.year, month: transaction.date.month, day: transaction.date.day
      ))
    } ?? .now)
    _categoryID = State(initialValue: existing?.detail.categoryID)
    _notes = State(initialValue: existing?.detail.notes ?? "")
    _merchantID = State(initialValue: existing?.detail.merchantID)
    _tagIDs = State(initialValue: Set(existing?.detail.tagIDs ?? []))
  }

  private var currency: CurrencyCode? {
    existing?.amount.currency ?? store.accounts.first { $0.id == accountID }?.balance.currency
  }

  private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

  private var enteredAmount: Decimal? {
    if let existing, amountText == "\(existing.editingAmount)" { return existing.editingAmount }
    return AmountParser.parse(amountText)
  }

  private var canSave: Bool {
    !trimmedName.isEmpty && enteredAmount != nil && currency != nil && !isWorking
  }

  /// Every category, plus the one already set if the list could not be loaded.
  private var categories: [TransactionCategory] {
    var list = store.categories
    if let existing, let id = existing.detail.categoryID, !list.contains(where: { $0.id == id }) {
      list.append(TransactionCategory(id: id, name: existing.category))
    }
    return list
  }

  private var categoryName: String {
    categories.first { $0.id == categoryID }?.name ?? String(localized: "None")
  }

  private var merchantName: String {
    guard let merchantID else { return String(localized: "None") }
    if let merchant = store.merchants.first(where: { $0.id == merchantID }) { return merchant.name }
    // Not loaded yet: the transaction's own merchant, whose name is dropped
    // when it only repeats the title.
    if let existing, existing.detail.merchantID == merchantID {
      return existing.detail.merchantName ?? existing.merchant
    }
    return String(localized: "Chosen")
  }

  private var tagSummary: String {
    guard !tagIDs.isEmpty else { return String(localized: "None") }
    let known = (store.tagsStore?.tags ?? []) + (existing?.knownTags ?? [])
    let names = tagIDs.compactMap { id in known.first { $0.id == id }?.name }.sorted()
    return names.count == tagIDs.count ? names.joined(separator: ", ") : String(localized: "\(tagIDs.count) chosen")
  }

  var body: some View {
    NavigationStack {
      if let currencyMismatch {
        confirmation(currencyMismatch.saved, requested: currencyMismatch.requested)
      } else if let pendingCreate {
        retryView(pendingCreate)
      } else {
        editor
      }
    }
  }

  private func retryView(_ submission: TransactionEditingStore.Submission) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let errorMessage { Notice(errorMessage, kind: .warning) }
        VStack(alignment: .leading, spacing: 4) {
          Text(submission.draft.name).font(SureTheme.section)
          Text(submission.draft.classification == .income ? "Income" : "Expense").font(SureTheme.small)
          MoneyText(amount: FinanceFormatters.currency(submission.draft.amount))
        }
        .accessibilityElement(children: .combine)
        Text("Retry uses the original details and reference so Sure can return a transaction it already saved.")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
        Button("Retry") { submit(submission) }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        Button("Close and check Activity") {
          dismiss()
          checkActivity()
        }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.surface, ink: SureTheme.text))
      }
      .disabled(isWorking)
      .frame(maxWidth: 640, alignment: .leading)
      .padding(SureTheme.margin)
    }
    .interactiveDismissDisabled(isWorking)
    .navigationTitle("Save unconfirmed")
    .navigationBarTitleDisplayMode(.inline)
    .screenBackground()
  }

  /// The write succeeded. Replace Save with a receipt so it cannot be submitted twice.
  private func confirmation(_ saved: FinanceTransaction, requested: CurrencyCode) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        Notice(String(localized: "You entered \(requested.rawValue). Sure saved this transaction in \(saved.amount.currency.rawValue)."),
          kind: .warning)
        VStack(alignment: .leading, spacing: 4) {
          Text(saved.merchant).font(SureTheme.section)
          MoneyText(amount: FinanceFormatters.currency(saved.signedAmount))
        }
        .accessibilityElement(children: .combine)
      }
      .frame(maxWidth: 640, alignment: .leading)
      .padding(SureTheme.margin)
    }
    .screenBackground()
    .navigationTitle("Transaction saved")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button("Done") { dismiss() }
      }
    }
  }

  private var editor: some View {
    Group {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          Picker("Type", selection: $isIncome) {
            Text("Expense").tag(false)
            Text("Income").tag(true)
          }
          .pickerStyle(.segmented)
          .disabled(isWorking || existing?.permitsAmountChange == false)
          fields
            .disabled(isWorking)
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
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
            .disabled(isWorking)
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
      .sheet(isPresented: $isNamingCategory) {
        NameEntrySheet(title: "New category", action: "Add category") { name in
          do {
            categoryID = try await store.createCategory(name: name).id
            return nil
          } catch {
            let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
            return failure.isCancellation ? nil : failure.message
          }
        }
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
        FormRow("Account") {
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
      FormRow("Name") {
        TextField("Who it was with", text: $name)
          .multilineTextAlignment(.trailing)
          .accessibilityIdentifier("transaction-name-field")
      }
      RowRule(inset: .text)
      FormRow("Amount") {
        HStack(spacing: 6) {
          TextField("0.00", text: $amountText)
            .accessibilityLabel("Amount")
            .disabled(existing?.permitsAmountChange == false)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .keyboardType(.decimalPad)
            .accessibilityIdentifier("transaction-amount-field")
            .amountPrivacy(existing?.permitsAmountChange == false)
          if let currency {
            Text(currency.rawValue).foregroundStyle(SureTheme.muted)
          }
        }
      }
      RowRule(inset: .text)
      FormRow("Date") {
        DatePicker("Date", selection: $date, displayedComponents: .date)
          .disabled(existing?.detail.isSplitParent == true)
          .labelsHidden()
      }
      RowRule(inset: .text)
      FormRow("Category") {
        Menu {
          Picker("Category", selection: $categoryID) {
            if existing?.detail.categoryID == nil { Text("None").tag(UUID?.none) }
            ForEach(categories) { category in
              Text(category.name).tag(UUID?.some(category.id))
            }
          }
          .pickerStyle(.inline)
          Button("New category…", systemImage: "plus") { isNamingCategory = true }
        } label: {
          HStack(spacing: 6) {
            Text(categoryName)
            Image(systemName: "chevron.up.chevron.down")
              .font(SureTheme.glyphSmall)
              .accessibilityHidden(true)
          }
          .foregroundStyle(SureTheme.text)
        }
        .accessibilityLabel("Category")
        .accessibilityValue(categoryName)
      }
      RowRule(inset: .text)
      NavigationLink {
        pickerPage("Merchant") {
          TransactionMerchantPicker(store: store, currentID: merchantID, goesBackOnPick: true) { merchantID = $0.id }
        }
      } label: {
        FormRow("Merchant") { linkValue(merchantName) }
      }
      .buttonStyle(RowButtonStyle())
      RowRule(inset: .text)
      if let tags = store.tagsStore {
        NavigationLink {
          pickerPage("Tags") {
            TransactionTagPicker(store: tags, selection: $tagIDs, known: existing?.knownTags ?? [])
          }
        } label: {
          FormRow("Tags") { linkValue(tagSummary) }
        }
        .buttonStyle(RowButtonStyle())
        RowRule(inset: .text)
      }
      TextField("Notes", text: $notes, axis: .vertical)
        .accessibilityIdentifier("transaction-notes-field")
        .lineLimit(1...5)
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }
    .font(SureTheme.body)
    .textFieldStyle(.plain)
    .rowGroup()
  }

  private func linkValue(_ value: String) -> some View {
    HStack(spacing: 8) {
      Text(value)
        .foregroundStyle(SureTheme.text)
        .lineLimit(1)
      DisclosureChevron()
    }
  }

  /// A picker pushed inside the sheet. What is chosen is kept here and sent
  /// with Save.
  private func pickerPage<Content: View>(
    _ title: LocalizedStringKey, @ViewBuilder content: () -> Content
  ) -> some View {
    ScrollView {
      content()
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
    }
    .scrollDismissesKeyboard(.interactively)
    .screenBackground()
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
  }

  /// A new transaction opened away from an account starts on the one used last.
  private func pickAccount() {
    guard existing == nil, accountID == nil,
          let last = UUID(uuidString: lastAccountID),
          store.accounts.contains(where: { $0.id == last }) else { return }
    accountID = last
  }

  private func save() {
    guard canSave, let decimal = enteredAmount, let currency,
          let day = try? LocalDate(date, in: .current) else { return }
    let direction: TransactionClassification = isIncome ? .income : .expense
    let note = notes.trimmingCharacters(in: .whitespacesAndNewlines)
    if let existing {
      guard let changes = TransactionUpdate(
        editing: existing, name: trimmedName, amount: decimal, classification: direction,
        date: day, categoryID: categoryID, notes: note, merchantID: merchantID, tagIDs: tagIDs
      ) else {
        errorMessage = String(localized: "That amount has more decimal places than \(currency.rawValue) uses.")
        return
      }
      guard changes != TransactionUpdate() else { dismiss(); return }
      run { .saved(try await store.update(id: existing.id, changes)) }
      return
    }
    guard let amount = Money(decimalValue: decimal, currency: currency) else {
      errorMessage = String(localized: "That amount has more decimal places than \(currency.rawValue) uses.")
      return
    }
    let draft = TransactionDraft(
      name: trimmedName, amount: amount, classification: direction,
      date: day, categoryID: categoryID, notes: note, merchantID: merchantID,
      tagIDs: tagIDs.isEmpty ? nil : tagIDs.sorted { $0.uuidString < $1.uuidString }
    )
    guard let accountID else { return }
    lastAccountID = accountID.uuidString
    submit(store.submission(draft, accountID: accountID))
  }

  private func submit(_ submission: TransactionEditingStore.Submission) {
    run {
      let saved: FinanceTransaction
      do {
        saved = try await store.create(submission)
      } catch let failure as TransactionEditingFailure {
        if failure.createOutcomeUnknown { pendingCreate = submission }
        throw failure
      }
      pendingCreate = nil
      if saved.amount.currency != submission.draft.amount.currency {
        currencyMismatch = (saved, submission.draft.amount.currency)
      }
      return .saved(saved)
    }
  }

  private func delete() {
    guard let existing else { return }
    run {
      try await store.delete(id: existing.id)
      return .deleted
    }
  }

  private func run(_ action: @escaping () async throws -> Outcome) {
    guard !isWorking else { return }
    if pendingCreate == nil { errorMessage = nil }
    isWorking = true
    Task {
      defer { isWorking = false }
      do {
        let outcome = try await action()
        onDone(outcome)
        if currencyMismatch == nil { dismiss() }
      } catch {
        let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
        if !failure.isCancellation { errorMessage = failure.message }
      }
    }
  }
}
