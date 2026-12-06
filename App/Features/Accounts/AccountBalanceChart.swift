import Charts
import SwiftUI

/// An account's balance day by day, as one line. The figures beside it carry
/// the amounts; `Double` is used here for the line's geometry only.
struct AccountBalanceChart: View {
  /// Oldest first, in one currency.
  var points: [AccountBalancePoint]

  var body: some View {
    Chart(points) { point in
      if points.count == 1 {
        PointMark(x: .value("Date", Self.date(point.date)), y: .value("Balance", Self.height(point.balance)))
          .foregroundStyle(SureTheme.accent)
      } else {
        LineMark(x: .value("Date", Self.date(point.date)), y: .value("Balance", Self.height(point.balance)))
          .foregroundStyle(SureTheme.accent)
          .interpolationMethod(.monotone)
          .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
      }
    }
    .chartYScale(domain: .automatic(includesZero: false))
    .chartYAxis(.hidden)
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 4)) { _ in
        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
    }
    .frame(height: 160)
  }

  private static func date(_ day: LocalDate) -> Date {
    Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) ?? .distantPast
  }

  private static func height(_ money: Money) -> Double {
    NSDecimalNumber(decimal: money.decimalValue).doubleValue
  }
}
