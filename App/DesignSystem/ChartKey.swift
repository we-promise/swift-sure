import SwiftUI

/// A dot and a name for one series of a chart or one part of a bar.
struct ChartKey: View {
  var color: Color
  var label: String

  var body: some View {
    HStack(spacing: 6) {
      Circle().fill(color).frame(width: 8, height: 8)
      Text(label)
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
    }
    .accessibilityHidden(true)
  }
}
