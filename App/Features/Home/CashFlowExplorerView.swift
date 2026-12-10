import SwiftUI

/// The month's cash flow full screen, opened from the Home card: every
/// subcategory, room to read, pinch to zoom and drag to move around. Zoom
/// in, out and back to fit are also toolbar buttons, for VoiceOver and for
/// one hand. The chart scrolls under a header that does not move.
struct CashFlowExplorerView: View {
  let graph: CashFlowGraph
  let monthLabel: String
  @Environment(\.dismiss) private var dismiss
  @State private var zoom: CGFloat = 1

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      header
      CashFlowChart(graph: graph, zoom: $zoom)
    }
    .padding(.horizontal, SureTheme.margin)
    .padding(.bottom, 8)
    .screenBackground()
  }

  /// Drawn in the page rather than as a navigation bar: the system tucks a
  /// navigation bar away when the chart under it scrolls, taking Done with it.
  private var header: some View {
    HStack(spacing: 8) {
      Button("Done") { dismiss() }
        .buttonStyle(PillButtonStyle())
      Text(monthLabel)
        .font(SureTheme.bodyStrong)
        .foregroundStyle(SureTheme.text)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      Button("Zoom out", systemImage: "minus.magnifyingglass") { setZoom(zoom / 1.5) }
        .disabled(zoom <= CashFlowChart.zoomRange.lowerBound)
      Button("Fit to screen", systemImage: "arrow.down.right.and.arrow.up.left") { setZoom(1) }
        .disabled(zoom == 1)
      Button("Zoom in", systemImage: "plus.magnifyingglass") { setZoom(zoom * 1.5) }
        .disabled(zoom >= CashFlowChart.zoomRange.upperBound)
    }
    .buttonStyle(IconButtonStyle())
    .padding(.top, 8)
  }

  /// Not animated: the chart is laid out again at the new size, and the
  /// drawn bands cannot follow the labels through an animation.
  private func setZoom(_ value: CGFloat) {
    zoom = min(max(value, CashFlowChart.zoomRange.lowerBound), CashFlowChart.zoomRange.upperBound)
  }
}
