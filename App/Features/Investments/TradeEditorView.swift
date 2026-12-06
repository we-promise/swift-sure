import SwiftUI

/// Adds a buy or a sell to a Sure investment account, or edits a trade.
struct TradeEditorView: View {
  enum Target {
    case new
    case existing(Trade)
  }

  private let store: InvestmentsStore
  private let existing: Trade?
  /// What the form opened with, to tell whether the trade's terms changed.
  private let opened: (side: TradeSide, quantity: String, price: String)

  @Environment(\.dismiss) private var dismiss
  @State private var accountID: UUID?
  @State private var side: TradeSide
  /// Nil means the ticker is typed by hand.
  @State private var securityID: UUID?
  @State private var ticker = ""
  @State private var quantityText: String
  @State private var priceText: String
  @State private var date: Date
  @State private var notes: String
  @State private var isWorking = false
  @State private var errorMessage: String?

  init(store: InvestmentsStore, target: Target) {
    self.store = store
    let existing: Trade? = if case .existing(let trade) = target { trade } else { nil }
    self.existing = existing
    opened = (
      existing?.side ?? .buy,
      existing.map { "\(abs($0.quantity))" } ?? "",
      existing?.priceValue.map { "\($0)" } ?? ""
    )
    _accountID = State(initialValue: store.accountID)
    _side = State(initialValue: opened.side)
    _quantityText = State(initialValue: opened.quantity)
    _priceText = State(initialValue: opened.price)
    _date = State(initialValue: existing.flatMap { trade in
      Calendar.current.date(from: DateComponents(year: trade.date.year, month: trade.date.month, day: trade.date.day))
    } ?? .now)
    _notes = State(initialValue: existing?.notes ?? "")
  }

  private var account: FinanceAccount? { store.accounts.first { $0.id == accountID } }
  private var trimmedTicker: String { ticker.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var quantity: Decimal? { AmountParser.parse(quantityText) }
  private var price: Decimal? { AmountParser.parse(priceText) }
  private var currencyLabel: String? { existing?.currency.rawValue ?? account?.balance.currency.rawValue }

  /// An edit that leaves the kind, quantity and price alone does not send them.
  private var termsChanged: Bool {
    side != opened.side || quantityText != opened.quantity || priceText != opened.price
  }

  private var canSave: Bool {
    guard !isWorking else { return false }
    if existing != nil { return !termsChanged || (quantity != nil && price != nil) }
    return account != nil && quantity != nil && price != nil && (securityID != nil || !trimmedTicker.isEmpty)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          Picker("Kind", selection: $side) {
            ForEach(TradeSide.allCases) { Text($0.label).tag($0) }
          }
          .pickerStyle(.segmented)
          fields
          if existing != nil, termsChanged, quantity == nil || price == nil {
            hint("To change the kind, the shares or the price, enter both the shares and the price.")
          } else if existing == nil {
            hint("Sure works out the holdings again after a trade. That can take a moment.")
          }
          if let errorMessage { Notice(errorMessage) }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .scrollDismissesKeyboard(.interactively)
      .screenBackground()
      .navigationTitle(existing == nil ? "New trade" : "Edit trade")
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
      .task {
        if existing == nil, store.securities.isEmpty { await store.loadSecurities() }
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
        if !store.securities.isEmpty {
          FormRow("Security") {
            Picker("Security", selection: $securityID) {
              Text("Type a ticker").tag(UUID?.none)
              ForEach(store.securities) { security in
                Text(security.displayName).tag(UUID?.some(security.id))
              }
            }
            .labelsHidden()
            .tint(SureTheme.text)
          }
          RowRule(inset: .text)
        }
        if securityID == nil {
          FormRow("Ticker") {
            TextField("Such as AAPL", text: $ticker)
              .multilineTextAlignment(.trailing)
              .autocorrectionDisabled()
              #if os(iOS)
              .textInputAutocapitalization(.characters)
              #endif
              .accessibilityIdentifier("trade-ticker-field")
          }
          RowRule(inset: .text)
        }
      }
      FormRow("Shares") {
        TextField("0", text: $quantityText)
          .multilineTextAlignment(.trailing)
          .monospacedDigit()
          #if os(iOS)
          .keyboardType(.decimalPad)
          #endif
          .accessibilityIdentifier("trade-quantity-field")
      }
      RowRule(inset: .text)
      FormRow("Price per share") {
        HStack(spacing: 6) {
          TextField(existing?.price ?? "0.00", text: $priceText)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            #if os(iOS)
            .keyboardType(.decimalPad)
            #endif
            .accessibilityIdentifier("trade-price-field")
          if let currencyLabel {
            Text(currencyLabel).foregroundStyle(SureTheme.muted)
          }
        }
      }
      RowRule(inset: .text)
      FormRow("Date") {
        DatePicker("Date", selection: $date, displayedComponents: .date)
          .labelsHidden()
      }
      if existing != nil {
        RowRule(inset: .text)
        TextField("Notes", text: $notes, axis: .vertical)
          .lineLimit(1...5)
          .padding(.horizontal, 16)
          .padding(.vertical, 16)
      }
    }
    .font(SureTheme.body)
    .textFieldStyle(.plain)
    .rowGroup()
  }

  private func hint(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .padding(.horizontal, 4)
  }

  /// With one account to choose from, it is chosen.
  private func pickAccount() {
    guard existing == nil, accountID == nil, store.accounts.count == 1 else { return }
    accountID = store.accounts[0].id
  }

  private func save() {
    guard let day = try? LocalDate(date, in: .current) else { return }
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      let failure: String?
      if let existing {
        var terms: TradeChange.Terms?
        if termsChanged, let quantity, let price {
          terms = TradeChange.Terms(side: side, quantity: quantity, price: price)
        }
        failure = await store.update(existing, TradeChange(
          date: day, notes: notes.trimmingCharacters(in: .whitespacesAndNewlines), terms: terms
        ))
      } else if let account, let quantity, let price {
        failure = await store.add(TradeDraft(
          accountID: account.id, date: day, side: side, quantity: quantity, price: price,
          security: securityID.map(TradeDraft.SecurityChoice.known) ?? .ticker(trimmedTicker)
        ))
      } else {
        return
      }
      if let failure {
        errorMessage = failure
      } else {
        dismiss()
      }
    }
  }
}
