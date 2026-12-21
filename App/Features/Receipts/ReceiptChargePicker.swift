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
  @Environment(\.receiptStore) private var store
  @Environment(\.calendar) private var calendar
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accountNames) private var accountNames

  var body: some View {
    NavigationStack {
      VStack(spacing: 0) {
        HStack(spacing: 12) {
          if let store {
            ReceiptImage(store: store, receipt: receipt, pixels: 150)
              .frame(width: 36, height: 46)
              .clipShape(.rect(cornerRadius: 4))
              .accessibilityHidden(true)
          }
          ReceiptSummary(receipt: receipt, printed: printed, compact: true)
        }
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
      LazyVStack(alignment: .leading, spacing: SureTheme.gap) {
        ForEach(ReceiptChargeList.days(results)) { day in
          let sameYear = day.id.year == calendar.component(.year, from: receipt.savedAt)
          VStack(alignment: .leading, spacing: 8) {
            Text(sameYear ? FinanceFormatters.dayHeading(day.id) : FinanceFormatters.longDate(day.id))
              .font(SureTheme.smallStrong).foregroundStyle(SureTheme.muted)
              .padding(.horizontal, 4)
              .accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
              ForEach(day.charges) { charge in
                VStack(spacing: 0) {
                  if charge.id != day.charges.first?.id { RowRule(inset: .tile) }
                  choice(charge)
                }
              }
            }
            .rowGroup()
          }
        }
      }
      .padding(.bottom, SureTheme.gap)
    }
  }

  private func choice(_ charge: FinanceTransaction) -> some View {
    Button {
      choose(charge)
      dismiss()
    } label: {
      ReceiptChargeRow(charge: charge, layout: .day(list.scope == .suggested ? printed?.merchant : nil),
                       selected: selected == charge)
    }
    .buttonStyle(RowButtonStyle())
    .accessibilityAddTraits(selected == charge ? .isSelected : [])
    .accessibilityIdentifier("receipt-picker-charge")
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
