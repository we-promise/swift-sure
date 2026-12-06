import SwiftUI

/// A small grey pill for an action inside a row, such as Allow.
struct PillButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(SureTheme.smallStrong)
      .foregroundStyle(SureTheme.text)
      .padding(.horizontal, 14)
      .frame(minHeight: 36)
      .background(SureTheme.raised, in: .capsule)
      .frame(minHeight: 44)
      .contentShape(.rect)
      .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
  }
}
