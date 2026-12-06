import SwiftUI

/// The intro's white call-to-action button.
struct FirstRunPrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .foregroundStyle(FirstRunPalette.chartInk)
      .background(
        configuration.isPressed ? Color(white: 0.94) : .white,
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
      )
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.spring(duration: 0.2), value: configuration.isPressed)
  }
}
