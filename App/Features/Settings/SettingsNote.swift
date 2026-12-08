import SwiftUI

/// A line under a group of settings that says what they do.
struct SettingsNote: View {
  var text: LocalizedStringKey

  init(_ text: LocalizedStringKey) {
    self.text = text
  }

  var body: some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 4)
      .padding(.top, -8)
  }
}
