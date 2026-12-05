import SwiftUI

/// The background of every setup step after Welcome: near black, lit from two
/// corners in Sure green. It does not move.
struct SetupCanvas: View {
  var body: some View {
    ZStack {
      FirstRunPalette.night
      RadialGradient(
        colors: [FirstRunPalette.bright.opacity(0.34), .clear],
        center: UnitPoint(x: 0.9, y: 0.05), startRadius: 0, endRadius: 420
      )
      RadialGradient(
        colors: [FirstRunPalette.glow.opacity(0.9), .clear],
        center: UnitPoint(x: 0.05, y: 0.95), startRadius: 0, endRadius: 460
      )
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
