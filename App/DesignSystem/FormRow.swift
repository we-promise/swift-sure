import SwiftUI

/// One line of a form: what it is on the left, the control on the right.
struct FormRow<Control: View>: View {
  var label: LocalizedStringKey
  @ViewBuilder var control: Control

  init(_ label: LocalizedStringKey, @ViewBuilder control: () -> Control) {
    self.label = label
    self.control = control()
  }

  var body: some View {
    HStack(spacing: 12) {
      Text(label)
        .foregroundStyle(SureTheme.muted)
      Spacer(minLength: 0)
      control
    }
    .padding(.horizontal, 16)
    .frame(minHeight: 56)
  }
}
