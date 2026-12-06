import SwiftUI

/// Money with the cents set smaller and grey, so the whole units lead.
struct MoneyText: View {
  let amount: String
  var font: Font = SureTheme.figure
  var centsFont: Font = SureTheme.font(20, .semibold, relativeTo: .title3)
  var color: Color = SureTheme.text

  /// Splits "$14,824.57" into "$14,824" and ".57". Amounts without two
  /// trailing decimals come back whole.
  static func split(_ amount: String) -> (whole: String, cents: String) {
    let characters = Array(amount)
    guard characters.count > 3 else { return (amount, "") }
    let separator = characters[characters.count - 3]
    let decimals = characters.suffix(2)
    guard separator == "." || separator == ",", decimals.allSatisfy(\.isNumber) else {
      return (amount, "")
    }
    return (String(characters.dropLast(3)), String(characters.suffix(3)))
  }

  var body: some View {
    let parts = Self.split(amount)
    Text("\(Text(parts.whole).font(font).foregroundStyle(color))\(Text(parts.cents).font(centsFont).foregroundStyle(SureTheme.muted))")
      .tracking(-0.5)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .amountPrivacy()
      .accessibilityLabel(amount)
  }
}
