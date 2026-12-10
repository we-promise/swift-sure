import SwiftUI

/// The month's cash flow full screen, opened from the Home card: every
/// subcategory, room to read, pinch to zoom and drag to move around.
/// Done and Fit to screen are toolbar buttons. On a Duo both go to the side
/// strip; on an iPhone Done closes from the top left and Fit to screen sits
/// top right, by the thumb that zooms.
struct CashFlowExplorerView: View {
  let graph: CashFlowGraph
  let monthLabel: String
  @Environment(\.dismiss) private var dismiss
  @Environment(\.horizontalSizeClass) private var sizeClass
  @State private var zoom: CGFloat = 1

  var body: some View {
    NavigationStack {
      CashFlowChart(graph: graph, zoom: $zoom)
        .padding(.top, 8)
        .screenBackground()
        .navigationTitle(monthLabel)
        .navigationBarTitleDisplayMode(.inline)
        // The chart scrolls under the bar; the bar stays, with Done on it.
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
          // The side strip takes symbols; a word stays in the top bar.
          ToolbarItem(placement: sizeClass == .compact ? .cancellationAction : .primaryAction) {
            Button("Done", systemImage: "xmark") { dismiss() }
          }
          ToolbarItem(placement: .primaryAction) {
            // Not animated: the chart is laid out again at the new size,
            // and the drawn bands cannot follow the labels through an
            // animation.
            Button("Fit to screen", systemImage: "arrow.down.right.and.arrow.up.left") { zoom = 1 }
              .disabled(zoom == 1)
          }
        }
    }
  }
}
