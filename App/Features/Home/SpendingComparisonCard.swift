import SwiftUI

/// Running spending for a month against the month before it.
struct SpendingComparisonCard: View {
  var store: SpendingComparisonStore

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        Text("Spending")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        if let month = store.selectedMonth {
          Picker("Spending month", selection: Binding(
            get: { month },
            set: { month in Task { await store.select(month) } }
          )) {
            ForEach(store.months, id: \.self) { month in
              Text(FinanceFormatters.monthAndYear(month.start, calendar: Calendar(identifier: .gregorian)))
                .tag(month)
            }
          }
          .pickerStyle(.menu)
          .labelsHidden()
          .tint(SureTheme.text)
          // The menu brings its own padding; this lines its text up with the card.
          .padding(.trailing, -12)
          .padding(.vertical, -8)
        }
      }

      switch store.state {
      case .idle, .loading:
        if let last = store.lastLoaded {
          SpendingComparisonChart(comparison: last, isWallet: store.source == .wallet)
            .id(last.month)
        } else {
          LoadingLines(count: 4, label: "Loading spending comparison…")
        }
      case .unavailable:
        note(store.source == .wallet
          ? "Wallet spending is unavailable. Check Wallet access in Accounts."
          : "This Sure server doesn’t provide the cash flow this chart needs.")
      case .noWalletAccounts:
        note("No shared Wallet accounts. Manage Wallet access in Accounts.")
      case .multipleCurrencies:
        note("Wallet accounts use multiple currencies. A combined spending comparison is unavailable without currency conversion.")
      case .unknownCurrency:
        note("No Wallet spending or balance currency is available for this period yet.")
      case .failed:
        Notice("Couldn’t load spending comparison.", retry: { await store.refresh() })
          .padding(.horizontal, -4)
      case .loaded(let comparison):
        SpendingComparisonChart(comparison: comparison, isWallet: store.source == .wallet)
          .id(comparison.month)
      }

      if store.source == .wallet {
        Label("Wallet spending · On this device", systemImage: "wallet.bifold")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      } else if store.metadata?.source == .cache {
        Label {
          if let date = store.metadata?.fetchedAt {
            Text("Downloaded from Sure \(date, format: .dateTime.month().day().hour().minute())")
          } else {
            Text("Downloaded from Sure")
          }
        } icon: {
          Image(systemName: "internaldrive")
        }
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
    .task(id: store.accessIdentity) { await store.refreshIfNeeded() }
    // A load that was dropped leaves the store idle with nobody asking.
    // This asks again, in a task that outlives the card's own.
    .onChange(of: store.state == .idle) { _, isIdle in
      if isIdle { Task { await store.refreshIfNeeded() } }
    }
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
  }
}
