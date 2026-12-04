import SwiftUI

/// A chevron at the end of a row that opens another screen.
struct DisclosureChevron: View {
  var body: some View {
    Image(systemName: "chevron.right")
      .font(SureTheme.glyphSmall)
      .foregroundStyle(SureTheme.muted)
      .accessibilityHidden(true)
  }
}
