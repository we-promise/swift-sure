import SwiftUI

/// One month's income and spending, with a stepper to move between months.
struct MonthSummaryCard: View {
  var data: FinanceDataStore

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 0) {
        Text(data.reportingPeriodLabel)
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .contentTransition(.numericText())
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        if data.isLoadingReportingPeriod {
          ProgressView()
            .controlSize(.small)
            .padding(.trailing, 4)
            .accessibilityLabel("Loading month")
        }
        Button("Previous month", systemImage: "chevron.left") {
          Task { await data.selectPreviousReportingMonth() }
        }
        .disabled(data.isLoadingReportingPeriod)
        Button("Next month", systemImage: "chevron.right") {
          Task { await data.selectNextReportingMonth() }
        }
        .disabled(!data.canSelectNextReportingMonth || data.isLoadingReportingPeriod)
      }
      .buttonStyle(IconButtonStyle())
      // The buttons keep their 44pt targets; the row gives the extra back.
      .padding(.vertical, -8)
      .padding(.trailing, -12)

      if let summary = data.currentSummary {
        let leftOver = summary.netSavings.amount >= 0
        VStack(spacing: 0) {
          FigureRow(
            label: "Income",
            value: "+" + FinanceFormatters.currency(summary.income),
            valueColor: SureTheme.positive
          )
          gap
          FigureRow(label: "Spent", value: FinanceFormatters.currency(summary.spending))
          gap
          RowRule()
          gap
          FigureRow(
            label: leftOver ? "Left over" : "Overspent by",
            value: FinanceFormatters.currency(
              DecimalMoney(amount: summary.netSavings.amount.magnitude, currency: summary.netSavings.currency)
            ),
            valueColor: leftOver ? SureTheme.text : SureTheme.negative
          )
          if let savingsRate = summary.savingsRate {
            gap
            FigureRow(
              label: "Savings rate",
              value: savingsRate.formatted(.percent.precision(.fractionLength(0)))
            )
          }
        }
      } else if !data.isLoadingReportingPeriod {
        Text("Income and spending for this month are unavailable.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .cardSurface()
  }

  private var gap: some View {
    Spacer(minLength: 10).frame(maxHeight: 18)
  }
}
