import Charts
import SwiftUI

struct SpendingComparisonChart: View {
  static let heightAllowance: CGFloat = 48
  var comparison: SpendingComparison
  var isWallet = false
  @State private var selectedDay: Int?
  @State private var showingExplanation = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top) {
        currentSummary
        Spacer(minLength: 8)
        Button("About spending comparison", systemImage: "info.circle") {
          showingExplanation = true
        }
        .buttonStyle(IconButtonStyle())
        .foregroundStyle(SureTheme.muted)
        // Keeps the 44pt target while the icon sits in the card's corner.
        .padding(.top, -12)
        .padding(.trailing, -12)
        .popover(isPresented: $showingExplanation) {
          Text(isWallet
            ? LocalizedStringKey("Wallet spending stays on this device. It includes posted debits, excluding transfers. Credits and refunds aren’t deducted. Current-month totals compare the same elapsed days; past months compare full totals. The previous line shows its full month, folding any extra days into the final point.")
            : LocalizedStringKey("Spending totals come from Sure. The current month compares spending through the same day of the previous month. Past months compare full totals. The previous month’s line always shows its full total; extra days in a longer previous month are included in the final point."))
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.text)
            .padding()
            .frame(idealWidth: 320)
            .presentationCompactAdaptation(.popover)
        }
      }

      if comparison.isEmpty {
        Text("No spending in either month.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      } else {
        HStack(spacing: 16) {
          ChartKey(color: SureTheme.accent, label: monthLabel(comparison.month))
          ChartKey(color: SureTheme.track, label: monthLabel(comparison.month.shifted(by: -1)))
        }
        chart
        if let selectedDay {
          dailyDetails(day: selectedDay)
        }
      }
      RowRule()
      previousSummary
    }
  }

  /// The month's running total, and how it compares with the month before.
  private var currentSummary: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Spent \(FinanceFormatters.fullDate(comparison.month.start)) to \(FinanceFormatters.fullDate(comparison.current.last!.date))")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
      MoneyText(amount: money(comparison.currentTotal))
      Group {
        if comparison.delta < 0 {
          Text("\(money(-comparison.delta)) less than \(previousLabel)")
        } else if comparison.delta > 0 {
          Text("\(money(comparison.delta)) more than \(previousLabel)")
        } else {
          Text("The same as \(previousLabel)")
        }
      }
      .font(SureTheme.small)
      // More spending is the bad direction, so it takes the warning colour.
      .foregroundStyle(comparison.delta > 0 ? SureTheme.negative : comparison.delta < 0 ? SureTheme.positive : SureTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
      .amountPrivacy(comparison.delta != 0)
    }
    .accessibilityElement(children: .combine)
  }

  /// What the comparison is measured against: the same days of last month
  /// while the month is running, the whole month once it is over.
  private var previousLabel: String {
    let month = monthLabel(comparison.month.shifted(by: -1))
    return comparison.comparisonDay < comparison.previous.count
      ? String(localized: "by day \(comparison.comparisonDay) of \(month)")
      : month
  }

  private var previousSummary: some View {
    let month = monthLabel(comparison.month.shifted(by: -1))
    return FigureRow(
      label: comparison.comparisonDay < comparison.previous.count
        ? "\(month), days 1–\(comparison.comparisonDay)"
        : "\(month)",
      value: money(comparison.previousTotal)
    )
  }

  private var chart: some View {
    Chart {
      ForEach(comparison.previousPlot.indices, id: \.self) { index in
        let point = comparison.previousPlot[index]
        LineMark(
          x: .value("Day", index + 1),
          y: .value("Spending", coordinate(point.amount)),
          series: .value("Month", "previous")
        )
        .foregroundStyle(SureTheme.track)
        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .interpolationMethod(.monotone)
        .accessibilityLabel(FinanceFormatters.fullDate(point.date))
        .accessibilityValue(money(point.amount))
      }
      ForEach(comparison.current, id: \.date) { point in
        LineMark(
          x: .value("Day", point.date.day),
          y: .value("Spending", coordinate(point.amount)),
          series: .value("Month", "current")
        )
        .foregroundStyle(SureTheme.accent)
        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        .interpolationMethod(.monotone)
        .accessibilityLabel(FinanceFormatters.fullDate(point.date))
        .accessibilityValue(money(point.amount))
      }
      if let last = comparison.current.last {
        PointMark(x: .value("Day", last.date.day), y: .value("Spending", coordinate(last.amount)))
          .foregroundStyle(SureTheme.accent)
          .symbolSize(28)
          .accessibilityHidden(true)
      }
      if let selectedDay {
        RuleMark(x: .value("Day", selectedDay))
          .foregroundStyle(SureTheme.muted.opacity(0.4))
          .accessibilityHidden(true)
      }
    }
    .chartXScale(domain: 1...comparison.month.dayCount)
    .chartXAxis {
      AxisMarks(values: [1, (comparison.month.dayCount + 1) / 2, comparison.month.dayCount]) { value in
        AxisValueLabel(anchor: value.as(Int.self) == 1 ? .topLeading : value.as(Int.self) == comparison.month.dayCount ? .topTrailing : .top) {
          if let day = value.as(Int.self), let date = try? comparison.month.date(day: day) {
            Text(FinanceFormatters.monthAndDay(date))
              .font(SureTheme.font(12, relativeTo: .caption))
              .foregroundStyle(SureTheme.muted)
          }
        }
      }
    }
    .chartYAxis {
      AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
        AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(SureTheme.rule)
        AxisValueLabel {
          if let amount = value.as(Double.self) {
            Text(FinanceFormatters.wholeCurrency(DecimalMoney(amount: Decimal(amount), currency: comparison.currency)))
              .font(SureTheme.font(12, relativeTo: .caption))
              .foregroundStyle(SureTheme.muted)
              .amountPrivacy()
          }
        }
      }
    }
    .chartXSelection(value: $selectedDay)
    .frame(minHeight: 170 - Self.heightAllowance, idealHeight: 170, maxHeight: .infinity)
    .accessibilityLabel("Cumulative spending comparison")
    .accessibilityHint("Daily totals for the selected and previous months")
  }

  private func dailyDetails(day: Int) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      if day > 0, day <= comparison.current.count {
        let point = comparison.current[day - 1]
        Text("\(FinanceFormatters.fullDate(point.date)): \(money(point.amount))")
      }
      if day > 0, day <= comparison.previousPlot.count {
        let point = comparison.previousPlot[day - 1]
        Text("\(FinanceFormatters.fullDate(point.date)): \(money(point.amount))")
          .foregroundStyle(SureTheme.muted)
      }
    }
    .font(SureTheme.small)
    .foregroundStyle(SureTheme.text)
    .amountPrivacy()
    .accessibilityElement(children: .combine)
  }

  private func monthLabel(_ month: SpendingMonth) -> String {
    FinanceFormatters.monthAndYear(month.start, calendar: Calendar(identifier: .gregorian))
  }

  private func money(_ amount: Decimal) -> String {
    FinanceFormatters.currency(DecimalMoney(amount: amount, currency: comparison.currency))
  }

  // Floating point is used only for chart geometry, never financial totals.
  private func coordinate(_ amount: Decimal) -> Double {
    NSDecimalNumber(decimal: amount).doubleValue
  }
}
