import SwiftUI

/// One kind of record in the import list: what it is, how many, and where
/// its turn has got to.
struct SetupImportRow: View {
  enum Stage: Equatable {
    /// Its turn has not come.
    case waiting
    /// Its turn, and its records are still on their way.
    case working
    /// Counting up to what came in; the number so far.
    case counting(Int)
    /// Its turn is over: what the import says about it.
    case landed(SetupImportItem.State)
  }

  var kind: SetupImportItem.Kind
  var stage: Stage
  /// Why it failed; replaces "Couldn’t load" once the row has landed.
  var note: String? = nil

  var body: some View {
    HStack(spacing: 14) {
      Group {
        if isDone {
          Image(systemName: "checkmark")
            .font(.system(size: 15, weight: .bold))
            .transition(.scale.combined(with: .opacity))
        } else {
          SureSymbol(symbol, size: 17)
            .transition(.opacity)
        }
      }
        .foregroundStyle(isDone ? FirstRunPalette.chartInk : SetupPalette.ink.opacity(0.8))
        .frame(width: 32, height: 32)
        .background(isDone ? FirstRunPalette.bright : SetupPalette.ink.opacity(0.1), in: Circle())
        .scaleEffect(isDone ? 1 : 0.92)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(SureTheme.body)
          .foregroundStyle(SetupPalette.ink.opacity(stage == .waiting ? 0.5 : 1))
        if let shownNote {
          Text(shownNote)
            .font(SureTheme.small)
            .foregroundStyle(SetupPalette.groupDetail)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      Spacer(minLength: 8)
      trailing
    }
    .padding(.horizontal, 16)
    .padding(.vertical, shownNote == nil ? 0 : 10)
    .frame(minHeight: 60)
    .accessibilityElement(children: .combine)
  }

  private var shownNote: String? {
    if case .landed = stage { return note }
    return kind == .wallet ? note : nil
  }

  private var isDone: Bool {
    if case .landed(.done) = stage { return true }
    return false
  }

  @ViewBuilder private var trailing: some View {
    switch stage {
    case .waiting, .landed(.waiting):
      EmptyView()
    case .working, .landed(.working):
      ProgressView().tint(SetupPalette.ink).accessibilityLabel("Importing")
    case .counting(let count):
      number(count).foregroundStyle(SetupPalette.ink.opacity(0.7))
    case .landed(.done(let count)):
      if let count { number(count) }
    case .landed(.pending):
      Image(systemName: "clock").accessibilityLabel("Pending")
    case .landed(.failed):
      if shownNote == nil {
        Text("Couldn’t load")
          .font(SureTheme.small)
          .foregroundStyle(SetupPalette.ink.opacity(0.6))
      } else {
        Image(systemName: "exclamationmark.circle.fill")
          .foregroundStyle(SetupPalette.problem)
          .accessibilityLabel("Failed")
      }
    }
  }

  private func number(_ count: Int) -> some View {
    Text(count, format: .number)
      .font(SureTheme.bodyStrong.monospacedDigit())
      .contentTransition(.numericText(value: Double(count)))
  }

  private var title: LocalizedStringKey {
    switch kind {
    case .accounts: "Accounts"
    case .transactions: "Transactions"
    case .budgets: "Budget categories"
    case .wallet: "Apple Wallet"
    }
  }

  private var symbol: String {
    switch kind {
    case .accounts: "building.columns"
    case .transactions: "list.bullet"
    case .budgets: "chart.pie"
    case .wallet: "wallet.bifold"
    }
  }
}
