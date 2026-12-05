import SwiftUI

/// A label and its figure on one line inside a card.
struct FigureRow: View {
  var label: LocalizedStringKey
  var value: String
  var valueColor: Color = SureTheme.text

  var body: some View {
    NameAmount {
      Text(label)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.muted)
    } amount: {
      Text(value)
        .font(SureTheme.bodyStrong)
        .monospacedDigit()
        .foregroundStyle(valueColor)
    }
    .accessibilityElement(children: .combine)
  }
}
