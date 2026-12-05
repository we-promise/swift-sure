import SwiftUI

/// The background of every setup step after Welcome: a `SureSky`, shaded a
/// little so white text and glass rows stay readable over its brightest
/// spots.
struct SetupCanvas: View {
  var sky: SureSky = .forest

  var body: some View {
    ZStack {
      SureSkyView(sky: sky)
      Color.black.opacity(0.22)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
