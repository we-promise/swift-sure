import SwiftUI

/// One budget category: its tile and name, what was spent, and a bar
/// against its limit.
struct BudgetCategoryRow: View {
  var category: BudgetCategory
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let tint = Tint(name: category.name)
    HStack(alignment: .top, spacing: 12) {
      SureSymbol(category.symbol)
        .foregroundStyle(tint.ink)
        .frame(width: 40, height: 40)
        .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 8) {
        NameAmount {
          Text(category.name)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
        } amount: {
          Text(FinanceFormatters.currency(category.spent))
            .font(SureTheme.bodyStrong)
            .monospacedDigit()
            .foregroundStyle(SureTheme.text)
        }
        // Without this the bar below takes height from the line and the
        // amount is drawn scaled down.
        .fixedSize(horizontal: false, vertical: true)
        if !category.inheritsParentBudget {
          PaceBar(value: Self.coordinate(category.spent), limit: Self.coordinate(category.limit))
        }
        Text(caption)
          .font(SureTheme.small)
          .foregroundStyle(isOver ? SureTheme.negative : SureTheme.muted)
          .amountPrivacy()
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var isOver: Bool {
    !category.inheritsParentBudget && (category.available?.minorUnits ?? 0) < 0
  }

  /// "$120.00 left of $400.00", or how far over the limit the category is.
  private var caption: String {
    let limit = FinanceFormatters.currency(category.limit)
    if category.inheritsParentBudget {
      return String(localized: "Shares the parent budget of \(limit)")
    }
    guard let available = category.available, let size = available.magnitude else {
      return String(localized: "Budget \(limit)")
    }
    let amount = FinanceFormatters.currency(size)
    return available.minorUnits < 0
      ? String(localized: "\(amount) over the \(limit) budget")
      : String(localized: "\(amount) left of \(limit)")
  }

  // Floating point is used only for bar geometry, never financial totals.
  static func coordinate(_ money: Money) -> Double {
    NSDecimalNumber(decimal: money.decimalValue).doubleValue
  }
}
