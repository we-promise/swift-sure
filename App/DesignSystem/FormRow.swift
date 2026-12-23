import SwiftUI

/// At accessibility sizes the date picker and other fields need their own line.
struct FormRow<Control: View>: View {
  var label: LocalizedStringKey
  @ViewBuilder var control: Control
  @Environment(\.dynamicTypeSize) private var textSize

  init(_ label: LocalizedStringKey, @ViewBuilder control: () -> Control) {
    self.label = label
    self.control = control()
  }

  var body: some View {
    let stacked = textSize.isAccessibilitySize
    let layout = stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(spacing: 12))
    layout {
      Text(label)
        .foregroundStyle(SureTheme.muted)
      if !stacked { Spacer(minLength: 0) }
      control
    }
    .padding(.vertical, stacked ? 12 : 0)
    .padding(.horizontal, 16)
    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
  }
}
