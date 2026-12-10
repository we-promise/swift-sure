import SwiftUI

/// Where the month's money came from and where it went, for the month
/// `MonthSummaryCard` above it shows. It has no month stepper of its own.
/// When the month itself could not be read, that card says so and this one
/// stays away.
struct CashFlowCard: View {
  var data: FinanceDataStore
  @State private var exploring = false

  var body: some View {
    if let summary = data.currentSummary {
      card { content(summary.sankey) }
    } else if data.isLoadingReportingPeriod {
      card { LoadingLines(count: 4, label: "Loading cash flow…") }
    }
  }

  private func card(@ViewBuilder _ content: () -> some View) -> some View {
    let graph = data.currentSummary?.sankey.flatMap { $0.nodes.isEmpty ? nil : $0 }
    return VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 0) {
        Text("Cash flow")
          .font(SureTheme.section)
          .foregroundStyle(SureTheme.text)
          .accessibilityAddTraits(.isHeader)
        Spacer(minLength: 8)
        if graph != nil {
          Button("Explore full screen", systemImage: "arrow.up.left.and.arrow.down.right") { exploring = true }
            .buttonStyle(IconButtonStyle())
            // The button keeps its 44pt target; the row gives the extra back.
            .padding(.vertical, -8)
            .padding(.trailing, -12)
        }
      }
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
    .fullScreenCover(isPresented: $exploring) {
      if let graph {
        CashFlowExplorerView(graph: graph, monthLabel: data.reportingPeriodLabel)
      }
    }
  }

  @ViewBuilder
  private func content(_ graph: CashFlowGraph?) -> some View {
    if let graph, !graph.nodes.isEmpty {
      CashFlowChart(graph: graph)
      note("Refunds are taken off within each category, so these totals can differ from the ones above.")
    } else if graph != nil {
      note("Nothing came in or went out this month.")
    } else {
      note("The flow for this month isn’t available.")
    }
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
  }
}
