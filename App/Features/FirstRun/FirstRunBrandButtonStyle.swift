import SwiftUI

/// Sure green call-to-action for the moment of buying or having bought.
/// Dark text, because white on this green is too faint to read.
struct FirstRunBrandButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(FirstRunPalette.chartInk)
      .background(
        configuration.isPressed ? FirstRunPalette.bright.opacity(0.85) : FirstRunPalette.bright,
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
      )
      .opacity(isEnabled ? 1 : 0.7)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.spring(duration: 0.2), value: configuration.isPressed)
  }
}
