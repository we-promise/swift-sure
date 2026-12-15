import SwiftUI

struct ReceiptChargePicker: View {
  let receipt: Receipt
  let printed: ReceiptPrint?
  let suggestions: [FinanceTransaction]
  let expenses: [FinanceTransaction]
  let selected: FinanceTransaction?
  let choose: (FinanceTransaction) -> Void
  @State var list: ReceiptChargeList
  @State private var filtered: (query: ReceiptChargeList, rows: [FinanceTransaction])?
  @State private var names: [UUID: String] = [:]
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accountNames) private var accountNames

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        ReceiptSummary(receipt: receipt, printed: printed)
          .padding(.horizontal, 4)
          .padding(.vertical, 12)
        if !suggestions.isEmpty {
          Picker("Transactions", selection: $list.scope) {
            Text("Suggested").tag(ReceiptChargeList.Scope.suggested)
            Text("All expenses").tag(ReceiptChargeList.Scope.all)
          }
          .pickerStyle(.segmented)
        }
        HStack {
          if let count = results?.count {
            Text(count == 1 ? String(localized: "1 transaction") : String(localized: "\(count.formatted()) transactions"))
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
          }
          Spacer()
          if names.count > 1 { accountMenu }
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 4)
        ScrollView {
          if let results {
            rows(results)
          } else {
            LoadingLines(label: "Filtering transactions", style: .rows).cardSurface()
          }
        }
        .scrollDismissesKeyboard(.interactively)
        .id(list)
      }
      .frame(maxWidth: 640, maxHeight: .infinity, alignment: .topLeading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .screenBackground()
      .navigationTitle("Choose transaction")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .searchButton(text: $list.search, prompt: "Merchant, account, date or amount")
      .onAppear {
        names = expenses.reduce(into: [UUID: String]()) { result, charge in
          if result[charge.accountID] == nil {
            result[charge.accountID] = charge.detail.accountName ?? accountNames[charge.accountID]
          }
        }
      }
      .task(id: list) { [list] in
        let source = list.scope == .suggested ? suggestions : expenses
        guard list.isFiltered,
              let rows = try? await list.results(source, accountNames: accountNames),
              !Task.isCancelled else { return }
        filtered = (list, rows)
      }
    }
  }

  private var results: [FinanceTransaction]? {
    guard list.isFiltered else { return list.scope == .suggested ? suggestions : expenses }
    return filtered?.query == list ? filtered?.rows : nil
  }

  @ViewBuilder
  private func rows(_ results: [FinanceTransaction]) -> some View {
    if results.isEmpty {
      Text("No transactions match these filters.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 16)
    } else {
      LazyVStack(spacing: 0) {
        ForEach(results) { charge in
          VStack(spacing: 0) {
            if charge.id != results.first?.id { RowRule(inset: .text) }
            Button {
              choose(charge)
              dismiss()
            } label: {
              ReceiptChargeRow(charge: charge, comparing: list.scope == .suggested ? printed?.merchant : nil,
                               selected: selected == charge)
            }
            .buttonStyle(RowButtonStyle())
            .accessibilityAddTraits(selected == charge ? .isSelected : [])
            .accessibilityIdentifier("receipt-picker-charge")
          }
        }
      }
      .rowGroup()
    }
  }

  private var accountMenu: some View {
    Menu {
      Picker("Account", selection: $list.accountID) {
        Text("All accounts").tag(UUID?.none)
        ForEach(names.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }, id: \.key) { entry in
          Text(entry.value).tag(Optional(entry.key))
        }
      }
    } label: {
      HStack(spacing: 5) {
        Text(list.accountID.flatMap { names[$0] } ?? String(localized: "All accounts"))
          .font(SureTheme.smallStrong)
        Image(systemName: "chevron.down").font(SureTheme.glyphSmall)
      }
      .frame(minHeight: 48)
      .foregroundStyle(SureTheme.text)
    }
    .accessibilityIdentifier("receipt-account")
  }
}

struct ReceiptChargeRow: View {
  let charge: FinanceTransaction
  var comparing: String?
  var selected: Bool?
  @Environment(\.accountNames) private var accountNames

  var body: some View {
    let date = FinanceFormatters.fullDate(charge.date)
    let sameMerchant = comparing?.localizedCaseInsensitiveCompare(charge.merchant) == .orderedSame
    let account = charge.detail.accountName ?? accountNames[charge.accountID]
    HStack(spacing: 12) {
      if let selected {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 22))
          .foregroundStyle(selected ? SureTheme.primary : SureTheme.muted)
          .accessibilityHidden(true)
      }
      NameAmount {
        VStack(alignment: .leading, spacing: 3) {
          Text(sameMerchant ? date : charge.merchant)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
          let details = [account, sameMerchant ? nil : date, charge.detail.isPending ? String(localized: "Pending") : nil]
            .compactMap { $0 }.joined(separator: " · ")
          if !details.isEmpty {
            Text(details).font(SureTheme.small).foregroundStyle(SureTheme.muted)
          }
          if let statement = charge.detail.statementDescription, !statement.isEmpty, statement != charge.merchant {
            PrivateProse(statement, font: SureTheme.small, color: SureTheme.muted)
          }
        }
      } amount: {
        Text(charge.displayAmount).font(SureTheme.bodyStrong).foregroundStyle(SureTheme.text)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 13)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
