import SwiftUI

/// A label and its figure on one line inside a card. Privacy mode blurs the
/// figure unless it is not an amount (a date, a name, a count).
struct FigureRow: View {
  var label: LocalizedStringKey
  var value: String
  var valueColor: Color = SureTheme.text
  var isAmount = true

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
        .amountPrivacy(isAmount)
    }
    .accessibilityElement(children: .combine)
  }
}

/// One line of a detail screen's facts, for a `FigureRow`. Only amounts are
/// blurred in privacy mode, so the dates and names around them stay legible.
struct FigureFact {
  var label: LocalizedStringKey
  var value: String
  var isAmount = false

  init(_ label: LocalizedStringKey, _ value: String, isAmount: Bool = false) {
    self.label = label
    self.value = value
    self.isAmount = isAmount
  }
}
