import SwiftUI

/// A titled group of rows on one panel, with rules between them.
struct MoreSection<Rows: View>: View {
  var title: LocalizedStringKey
  @ViewBuilder var rows: Rows

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(SureTheme.section)
        .foregroundStyle(SureTheme.text)
        .padding(.horizontal, 4)
        .accessibilityAddTraits(.isHeader)
      VStack(spacing: 0) {
        Group(subviews: rows) { subviews in
          ForEach(Array(subviews.enumerated()), id: \.offset) { index, row in
            if index > 0 { RowRule(inset: .tile) }
            row
          }
        }
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
    }
    .padding(.top, 8)
  }
}
