import SwiftUI

/// One kind of record in the import list: what it is, how many, and whether
/// it has landed.
struct SetupImportRow: View {
  var item: SetupImportItem

  var body: some View {
    HStack(spacing: 14) {
      Image(systemName: symbol)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(isDone ? FirstRunPalette.chartInk : SetupPalette.ink.opacity(0.8))
        .frame(width: 32, height: 32)
        .background(isDone ? FirstRunPalette.bright : SetupPalette.ink.opacity(0.1), in: Circle())
        .accessibilityHidden(true)
      Text(title)
        .font(SureTheme.body)
        .foregroundStyle(SetupPalette.ink.opacity(item.state == .waiting ? 0.5 : 1))
      Spacer(minLength: 8)
      trailing
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 60)
    .accessibilityElement(children: .combine)
  }

  private var isDone: Bool {
    if case .done = item.state { return true }
    return false
  }

  @ViewBuilder private var trailing: some View {
    switch item.state {
    case .waiting:
      EmptyView()
    case .working:
      ProgressView().tint(SetupPalette.ink).accessibilityLabel("Importing")
    case .done(let count):
      if let count {
        Text(count, format: .number)
          .font(SureTheme.bodyStrong.monospacedDigit())
      } else {
        Image(systemName: "checkmark")
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(FirstRunPalette.bright)
          .accessibilityLabel("Done")
      }
    case .failed:
      Text("Couldn’t load")
        .font(SureTheme.small)
        .foregroundStyle(SetupPalette.ink.opacity(0.6))
    }
  }

  private var title: LocalizedStringKey {
    switch item.kind {
    case .accounts: "Accounts"
    case .transactions: "Transactions"
    case .budgets: "Budget categories"
    case .wallet: "Apple Wallet"
    }
  }

  private var symbol: String {
    switch item.kind {
    case .accounts: "building.columns"
    case .transactions: "list.bullet"
    case .budgets: "chart.pie"
    case .wallet: "wallet.bifold"
    }
  }
}
