import SwiftUI

/// Dims a row while it is pressed.
struct RowButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .background(configuration.isPressed ? SureTheme.raised : Color.clear)
  }
}
