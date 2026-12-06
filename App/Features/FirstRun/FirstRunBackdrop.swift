import SwiftUI

/// Full-bleed Moraine Lake photograph, darkened toward the copy. `isDimmed`
/// shades the whole photo so a screen of rows stays legible over it.
struct FirstRunBackdrop: View {
  var isDimmed = false

  var body: some View {
    ZStack {
      Image("FirstRunBackdrop")
        .resizable()
        .scaledToFill()
      LinearGradient(
        stops: [
          .init(color: .black.opacity(0.28), location: 0),
          .init(color: .black.opacity(0), location: 0.18),
          .init(color: .black.opacity(0), location: 0.42),
          .init(color: .black.opacity(0.55), location: 0.66),
          .init(color: .black.opacity(0.82), location: 1)
        ],
        startPoint: .top,
        endPoint: .bottom
      )
      Color.black.opacity(isDimmed ? 0.45 : 0)
    }
    .accessibilityHidden(true)
  }
}
