import SwiftUI

/// Net worth, with what is owned against what is owed as shares of one bar.
struct NetWorthCard: View {
  var sheet: BalanceSheetRecord?
  /// True when the last refresh failed and the figures are the earlier ones.
  var isStale: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Net worth")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
        if let sheet {
          MoneyText(
            amount: FinanceFormatters.currency(sheet.netWorth),
            font: SureTheme.font(36, .semibold, relativeTo: .largeTitle)
          )
          .contentTransition(.numericText())
        } else {
          Text("Unavailable")
            .font(SureTheme.section)
            .foregroundStyle(SureTheme.muted)
        }
      }
      .accessibilityElement(children: .combine)
      if let sheet {
        let assets = max(Self.coordinate(sheet.assets.amount), 0)
        let debts = max(Self.coordinate(sheet.liabilities.amount), 0)
        if assets + debts > 0 {
          GeometryReader { geometry in
            let width = geometry.size.width - 2
            HStack(spacing: 2) {
              Capsule().fill(SureTheme.accent)
                .frame(width: max(width * assets / (assets + debts), 4))
              Capsule().fill(SureTheme.track)
            }
          }
          .frame(height: 8)
          .accessibilityHidden(true)
        }
        VStack(spacing: 10) {
          legend(color: SureTheme.accent, label: "Assets", value: sheet.assets)
          legend(color: SureTheme.track, label: "Debts", value: sheet.liabilities)
        }
      }
      if isStale {
        Notice("Net worth couldn’t be refreshed.", kind: .warning)
          .padding(.horizontal, -4)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  private func legend(color: Color, label: LocalizedStringKey, value: DecimalMoney) -> some View {
    HStack(spacing: 8) {
      Circle().fill(color).frame(width: 8, height: 8)
        .accessibilityHidden(true)
      FigureRow(label: label, value: FinanceFormatters.currency(value))
    }
  }

  // Floating point is used only for bar geometry, never financial totals.
  private static func coordinate(_ amount: Decimal) -> Double {
    NSDecimalNumber(decimal: amount).doubleValue
  }
}
