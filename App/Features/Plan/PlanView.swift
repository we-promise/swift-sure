import SwiftUI

/// The Plan tab: this month's budget, as a whole and by category.
struct PlanView: View {
  var data: FinanceDataStore
  var hasSyncAccess: Bool

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          Text("Plan")
            .font(SureTheme.title)
            .foregroundStyle(SureTheme.text)
            .accessibilityAddTraits(.isHeader)
          content
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
      .screenBackground()
      .titleInPage()
      .refreshable { await data.refresh() }
      .task {
        if data.state == .idle { await data.refresh() }
      }
    }
  }

  @ViewBuilder
  private var content: some View {
    switch data.state {
    case .idle, .loading:
      LoadingLines(count: 4, label: "Loading budget…")
        .cardSurface()
    case .failed where !hasSyncAccess:
      SureServerRow(hasSyncAccess: false)
    case .needsConnection:
      SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to see your budget.")
    case .failed(let message):
      Notice(message, retry: { await data.refresh() })
    case .loaded:
      if let message = data.budgetError, data.budgets.isEmpty {
        Notice(message, retry: { await data.refresh() })
      } else if data.budgets.isEmpty {
        Text("No budget this month. Create one in Sure on the web and it shows up here.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .frame(maxWidth: .infinity, alignment: .leading)
          .cardSurface()
      } else {
        if data.budgetError != nil {
          Notice("Budget couldn’t be refreshed. Showing the last loaded values.", kind: .warning)
        }
        BudgetSummaryCard(totals: BudgetTotals(categories: data.budgets))
        categories
      }
    }
  }

  private var categories: some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionHeading("By category")
      VStack(spacing: 18) {
        ForEach(data.budgets) { category in
          BudgetCategoryRow(category: category)
        }
      }
      .cardSurface()
    }
  }
}
