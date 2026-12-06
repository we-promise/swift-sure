import SwiftUI

/// One holding: its ticker tile, name, the shares held and what they are worth.
struct HoldingRow: View {
  var holding: Holding

  var body: some View {
    HStack(spacing: 12) {
      LetterTile(name: holding.ticker, tint: Tint(name: holding.ticker))
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(holding.displayName)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(1)
          Text("\(holding.quantity.shareCount) × \(holding.price)")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .amountPrivacy()
            .lineLimit(1)
        }
      } amount: {
        Text(holding.amount)
          .font(SureTheme.bodyStrong)
          .monospacedDigit()
          .foregroundStyle(SureTheme.text)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(holding.displayName), \(holding.quantity.shareCount) shares at \(holding.price), worth \(holding.amount)")
  }
}
