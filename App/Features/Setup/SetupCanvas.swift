import SwiftUI

/// The background of every setup step after Welcome: a `SureSky`, shaded a
/// little toward the ground so text and glass rows stay readable over its
/// strongest spots.
struct SetupCanvas: View {
  @Environment(\.colorScheme) private var colorScheme
  var sky: SureSky = .forest

  var body: some View {
    ZStack {
      SureSkyView(sky: sky)
      // Pale skies need far less shade than night ones to stay readable.
      SetupPalette.ground.opacity(colorScheme == .light ? 0.05 : 0.22)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
