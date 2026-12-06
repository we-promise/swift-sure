import SwiftUI

/// One trade: what was traded, how many shares, when, and its value.
struct TradeRow: View {
  var trade: Trade
  /// Off on a screen that is about one account already.
  var showsAccount = true

  private var title: String { trade.security?.ticker ?? trade.name }

  private var detail: String {
    var parts = [trade.line, FinanceFormatters.monthAndDay(trade.date)]
    if showsAccount { parts.append(trade.accountName) }
    return parts.joined(separator: " · ")
  }

  var body: some View {
    HStack(spacing: 12) {
      LetterTile(name: title, tint: Tint(name: title))
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(1)
          Text(detail)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .lineLimit(1)
        }
      } amount: {
        Text(trade.amount)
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
  }
}
