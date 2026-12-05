import SwiftUI

/// Puts first run's lake behind a screen and keeps that screen dark in both
/// appearances, for the few places outside first run that sell something.
private struct LakeBackgroundModifier: ViewModifier {
  var isDimmed: Bool

  func body(content: Content) -> some View {
    content
      .background {
        GeometryReader { proxy in
          FirstRunBackdrop(isDimmed: isDimmed)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .ignoresSafeArea()
      }
      .background(FirstRunPalette.night)
      .environment(\.colorScheme, .dark)
      #if os(iOS)
      .toolbarColorScheme(.dark, for: .navigationBar, .tabBar)
      #endif
  }
}

extension View {
  /// `isDimmed` shades the whole photo for a screen with text higher up.
  func lakeBackground(isDimmed: Bool = false) -> some View {
    modifier(LakeBackgroundModifier(isDimmed: isDimmed))
  }
}
