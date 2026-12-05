import SwiftUI

/// The heading above a group of rows or a card, with room for one thing at
/// the trailing end.
struct SectionHeading<Trailing: View>: View {
  var title: LocalizedStringKey
  @ViewBuilder var trailing: Trailing

  var body: some View {
    HStack(alignment: .firstTextBaseline) {
      Text(title)
        .font(SureTheme.section)
        .foregroundStyle(SureTheme.text)
        .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 8)
      trailing
    }
    .padding(.horizontal, 4)
    .padding(.top, 8)
  }
}

extension SectionHeading where Trailing == EmptyView {
  init(_ title: LocalizedStringKey) {
    self.init(title: title) { EmptyView() }
  }
}
