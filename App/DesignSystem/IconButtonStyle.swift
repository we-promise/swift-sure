import SwiftUI

/// A round button that is only its icon. Prominent is for the one action a
/// screen is about, such as Send.
struct IconButtonStyle: ButtonStyle {
  var isProminent = false
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .labelStyle(.iconOnly)
      .font(SureTheme.glyph)
      .foregroundStyle(isProminent ? SureTheme.onPrimary : SureTheme.text)
      .frame(width: 44, height: 44)
      .background(isProminent ? SureTheme.primary : SureTheme.surface, in: .circle)
      .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
  }
}
