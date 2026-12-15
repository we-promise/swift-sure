import SwiftUI

/// One place to go: an icon, its name and a line on what is there.
struct DestinationRow: View {
  var title: LocalizedStringKey
  var detail: LocalizedStringKey
  var systemImage: String
  var isMenu = false

  var body: some View {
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
          .lineLimit(2)
          .multilineTextAlignment(.leading)
      }
      Spacer(minLength: 8)
      if isMenu {
        Image(systemName: "chevron.up.chevron.down")
          .font(SureTheme.glyphSmall)
          .foregroundStyle(SureTheme.muted)
          .accessibilityHidden(true)
      } else {
        DisclosureChevron()
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
