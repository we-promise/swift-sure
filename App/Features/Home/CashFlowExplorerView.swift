import SwiftUI

/// The month's cash flow full screen, opened from the Home card: every
/// subcategory, room to read, pinch to zoom and drag to move around. Zoom
/// in, out and back to fit are also toolbar buttons, for VoiceOver and for
/// one hand.
struct CashFlowExplorerView: View {
  let graph: CashFlowGraph
  let monthLabel: String
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var zoom: CGFloat = 1

  var body: some View {
    NavigationStack {
      CashFlowChart(graph: graph, zoom: $zoom)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, 8)
        .screenBackground()
        .navigationTitle(monthLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button("Done") { dismiss() }
          }
          ToolbarItemGroup(placement: .primaryAction) {
            Button("Zoom out", systemImage: "minus.magnifyingglass") { setZoom(zoom / 1.5) }
              .disabled(zoom <= CashFlowChart.zoomRange.lowerBound)
            Button("Fit to screen", systemImage: "arrow.down.right.and.arrow.up.left") { setZoom(1) }
              .disabled(zoom == 1)
            Button("Zoom in", systemImage: "plus.magnifyingglass") { setZoom(zoom * 1.5) }
              .disabled(zoom >= CashFlowChart.zoomRange.upperBound)
          }
        }
    }
  }

  private func setZoom(_ value: CGFloat) {
    withAnimation(reduceMotion ? nil : .spring(duration: 0.35)) {
      zoom = min(max(value, CashFlowChart.zoomRange.lowerBound), CashFlowChart.zoomRange.upperBound)
    }
  }
}
