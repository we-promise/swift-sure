import SwiftUI

/// The whole month: what is left of the budget, or how far over it is.
struct BudgetSummaryCard: View {
  var totals: BudgetTotals?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      if let totals, let remaining = totals.remaining, let size = remaining.magnitude {
        let isOver = remaining.minorUnits < 0
        VStack(alignment: .leading, spacing: 4) {
          Text(isOver ? "Over budget by" : "Left to spend")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
          MoneyText(
            amount: FinanceFormatters.currency(size),
            color: isOver ? SureTheme.negative : SureTheme.text
          )
          Text("\(FinanceFormatters.currency(totals.spent)) spent of \(FinanceFormatters.currency(totals.limit))")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .amountPrivacy()
        }
        .accessibilityElement(children: .combine)
        PaceBar(
          value: BudgetCategoryRow.coordinate(totals.spent),
          limit: BudgetCategoryRow.coordinate(totals.limit)
        )
      } else {
        Text("Categories use more than one currency, so there is no total for the month.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }
}
