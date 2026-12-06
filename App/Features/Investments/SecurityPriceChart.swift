import Charts
import SwiftUI

/// A security's price over time, in one currency.
struct SecurityPriceChart: View {
  /// Oldest first, all in one currency.
  var prices: [SecurityPrice]

  var body: some View {
    Chart(prices) { price in
      LineMark(x: .value("Date", Self.day(price.date)), y: .value("Price", Self.coordinate(price.amount)))
        .foregroundStyle(SureTheme.accent)
        .interpolationMethod(.monotone)
        .accessibilityLabel(FinanceFormatters.fullDate(price.date))
        .accessibilityValue(price.price)
    }
    .chartYScale(domain: .automatic(includesZero: false))
    .chartXAxis {
      AxisMarks(values: .automatic(desiredCount: 3)) { _ in
        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
          .font(SureTheme.font(12, relativeTo: .caption))
          .foregroundStyle(SureTheme.muted)
      }
    }
    .chartYAxis {
      AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
        AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(SureTheme.rule)
        AxisValueLabel {
          if let amount = value.as(Double.self), let currency = prices.first?.currency {
            Text(FinanceFormatters.currency(DecimalMoney(amount: Decimal(amount), currency: currency)))
              .font(SureTheme.font(12, relativeTo: .caption))
              .foregroundStyle(SureTheme.muted)
              .amountPrivacy()
          }
        }
      }
    }
    .frame(height: 170)
    .accessibilityLabel("Price history")
  }

  /// Noon, so no time zone moves a price to the day before or after.
  private static func day(_ date: LocalDate) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar.date(from: DateComponents(year: date.year, month: date.month, day: date.day, hour: 12)) ?? .distantPast
  }

  // Floating point is used only for chart geometry, never for a price shown.
  private static func coordinate(_ amount: Decimal) -> Double {
    NSDecimalNumber(decimal: amount).doubleValue
  }
}
