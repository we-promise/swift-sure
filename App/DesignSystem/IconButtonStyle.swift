import SwiftUI

/// A round button that is only its icon. Prominent is for the one action a
/// screen is about, such as Send.
struct IconButtonStyle: ButtonStyle {
  var isProminent = false
  /// Another fill and ink for a prominent button, where a screen has its own.
  var fill: Color = SureTheme.primary
  var ink: Color = SureTheme.onPrimary
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .labelStyle(.iconOnly)
      .font(SureTheme.glyph)
      .foregroundStyle(isProminent ? ink : SureTheme.text)
      .frame(width: 44, height: 44)
      .background(isProminent ? fill : SureTheme.surface, in: .circle)
      .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
  }
}
