import SwiftUI

/// The Plan tab: this month's budget, as a whole and by category.
struct PlanView: View {
  var data: FinanceDataStore
  var hasSyncAccess: Bool
  /// What connecting a Sure server costs, for the screen shown without one.
  var serverOffer: FirstRunServerOffer = .unknown
  @Environment(\.budgetOverviewStore) private var overview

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
    // Read each time the tab comes forward: spending moves between visits.
    .task { await overview?.load() }
  }

  private var budget: some View {
    AdaptivePage { columns in
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          PageTitle("Plan")
          content(columns)
        }
        .frame(maxWidth: columns.pageWidth - 2 * SureTheme.margin, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
      }
    }
    .titleInPage("Plan")
    .refreshable {
      await data.refresh()
      await overview?.load()
    }
  }

  @ViewBuilder
  private func content(_ columns: PageColumns) -> some View {
    switch data.state {
    case .idle, .loading:
      loading(columns)
    case .loaded where data.budgetsResource.isLoading && !data.budgetsResource.hasValue:
      loading(columns)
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
        columns.sections {
          BudgetSummaryCard(totals: BudgetTotals(categories: data.budgets))
          if let figures = overview?.overview {
            BudgetOverviewCard(overview: figures)
          }
        } rows: {
          categories(split: columns.isSplit)
        }
      }
    }
  }

  private func loading(_ columns: PageColumns) -> some View {
    columns.sections {
      LoadingLines(count: 4, label: "Loading budget…").cardSurface()
      if overview != nil { LoadingLines(count: 6, label: "Loading month…").cardSurface() }
    } rows: {
      LoadingRowGroup(count: 6, label: "Loading categories…")
    }
  }

  private func categories(split: Bool) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      SectionHeading("By category")
        .padding(.horizontal, split ? SureTheme.margin : 0)
        .padding(.top, split ? 8 : 0)
      VStack(spacing: 18) {
        ForEach(data.budgets) { category in
          BudgetCategoryRow(category: category)
        }
      }
      .cardSurface()
    }
    .background(split ? SureTheme.surface : Color.clear, in: .rect(cornerRadius: SureTheme.cardRadius))
  }
}
