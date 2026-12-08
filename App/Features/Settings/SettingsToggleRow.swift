import SwiftUI

/// A switch in a settings group, shaped like `DestinationRow`.
struct SettingsToggleRow: View {
  var title: LocalizedStringKey
  var detail: LocalizedStringKey
  var systemImage: String
  @Binding var isOn: Bool

  var body: some View {
    Toggle(isOn: $isOn) {
      HStack(spacing: 12) {
        SureSymbol(systemImage)
          .foregroundStyle(SureTheme.muted)
          .frame(width: 40, height: 40)
          .background(SureTheme.raised, in: .circle)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Text(detail)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .tint(SureTheme.text)
    .accessibilityLabel(Text(title))
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
  }
}
