import SwiftUI

/// The background of every setup step after Welcome: a `SureSky`, shaded a
/// little toward the ground so text and glass rows stay readable over its
/// strongest spots.
struct SetupCanvas: View {
  var sky: SureSky = .forest

  var body: some View {
    ZStack {
      SureSkyView(sky: sky)
      SetupPalette.ground.opacity(0.22)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
