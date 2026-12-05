import SwiftUI

/// The Plan tab: this month's budget, as a whole and by category.
struct PlanView: View {
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  /// What connecting a Sure server costs, for the screen shown without one.
  var serverOffer: FirstRunServerOffer = .unknown

  /// With no Sure server there is no budget to show, so the tab sells one.
  private var needsServer: Bool {
    switch data.state {
    case .needsConnection: true
    case .failed: !hasSyncAccess
    case .idle, .loading, .loaded: false
    }
  }

  var body: some View {
    NavigationStack {
      if needsServer {
        PlanSetupView(hasSyncAccess: hasSyncAccess, offer: serverOffer)
      } else {
        budget
      }
    }
    .task {
      if data.state == .idle { await data.refresh() }
    }
  }

  private var budget: some View {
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
  }

  @ViewBuilder
  private var content: some View {
    switch data.state {
    case .idle, .loading:
      LoadingLines(count: 4, label: "Loading budget…")
        .cardSurface()
    case .needsConnection:
      // Shown by `PlanSetupView`; kept so the switch stays exhaustive.
      EmptyView()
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
