import SwiftUI

/// A bar for an amount measured against a limit.
///
/// The bar is as long as the larger of the two. The part up to the limit is
/// the accent colour and anything past it is red, with a gap where the limit
/// sits. Geometry only: the figures beside it carry the exact amounts.
struct PaceBar: View {
  var value: Double
  /// Nil or zero means there is nothing to measure against.
  var limit: Double?

  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width
      let limit = limit.flatMap { $0 > 0 ? $0 : nil }
      let full = max(limit ?? 0, value, 0.01)
      let within = min(value, limit ?? value)
      ZStack(alignment: .leading) {
        Capsule().fill(SureTheme.track)
        if value > 0 {
          Capsule()
            .fill(SureTheme.negative)
            .frame(width: max(width * value / full, 6))
          Capsule()
            .fill(SureTheme.accent)
            .frame(width: max(width * within / full, 6))
        }
        if let limit, value > limit {
          Rectangle()
            .fill(SureTheme.surface)
            .frame(width: 2)
            .offset(x: width * limit / full - 1)
        }
      }
    }
    .frame(height: 8)
    .accessibilityHidden(true)
  }
}
