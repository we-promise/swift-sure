import SwiftUI

/// Flat grey bars standing in for content that is on its way.
struct LoadingLines: View {
  var count = 3
  var label: LocalizedStringKey = "Loading"

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ForEach(0..<count, id: \.self) { index in
        RoundedRectangle(cornerRadius: 6)
          .fill(SureTheme.raised)
          .frame(maxWidth: index == 0 ? 180 : .infinity)
          .frame(height: index == 0 ? 28 : 16)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
  }
}
