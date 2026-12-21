import SwiftUI

/// A band of light that crosses a placeholder while its content loads. It
/// only shows on the placeholder's own shapes, and holds still under Reduce
/// Motion.
private struct ShimmerModifier: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var phase = 0.0

  func body(content: Content) -> some View {
    if reduceMotion {
      content
    } else {
      content
        .overlay {
          GeometryReader { proxy in
            let band = max(proxy.size.width * 0.45, 80)
            LinearGradient(
              colors: [.clear, SureTheme.surface.opacity(0.85), .clear],
              startPoint: .leading, endPoint: .trailing
            )
            .frame(width: band)
            .offset(x: -band + phase * (proxy.size.width + band))
          }
          .mask(content)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        }
        .onAppear {
          withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 }
        }
    }
  }
}

extension View {
  /// For placeholders standing in for content that is on its way.
  func shimmer() -> some View { modifier(ShimmerModifier()) }
}
