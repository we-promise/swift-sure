import SwiftUI

/// The month as Sure adds it up: income against what was expected, the budget
/// set for the month, all spending, and what no category has been given.
struct BudgetOverviewCard: View {
  var overview: BudgetOverview

  var body: some View {
    let rows = Self.rows(overview)
    if !rows.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        SectionHeading("Whole month")
        VStack(spacing: 14) {
          ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
            if index > 0 { RowRule() }
            FigureRow(label: LocalizedStringKey(row.label), value: row.value, valueColor: row.isOver ? SureTheme.negative : SureTheme.text)
          }
        }
        .cardSurface()
      }
    }
  }

  struct Row: Equatable {
    var label: String
    var value: String
    /// More was given to categories than the budget holds.
    var isOver = false
  }

  /// One line for each figure Sure sent, in reading order.
  static func rows(_ overview: BudgetOverview) -> [Row] {
    var rows: [Row] = []
    if let income = overview.expectedIncome {
      rows.append(Row(label: String(localized: "Income expected"), value: FinanceFormatters.currency(income)))
    }
    if let income = overview.actualIncome {
      rows.append(Row(label: String(localized: "Income so far"), value: FinanceFormatters.currency(income)))
    }
    if let budget = overview.budgetedSpending {
      rows.append(Row(label: String(localized: "Budget for the month"), value: FinanceFormatters.currency(budget)))
    }
    if let spent = overview.actualSpending {
      rows.append(Row(label: String(localized: "Spent, in a category or not"), value: FinanceFormatters.currency(spent)))
    }
    if let left = overview.availableToAllocate {
      if left.minorUnits < 0, let size = left.magnitude {
        rows.append(Row(label: String(localized: "Given to categories over the budget"), value: FinanceFormatters.currency(size), isOver: true))
      } else {
        rows.append(Row(label: String(localized: "Not given to a category"), value: FinanceFormatters.currency(left)))
      }
    }
    return rows
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: the budget is Sure's.
  @Entry var budgetOverviewStore: BudgetOverviewStore? = nil
}
