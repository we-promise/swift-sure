import SwiftUI

/// One transaction: a tile in its category's tint, who it was with, the
/// category, and the amount. Money coming in is green with a plus sign.
struct TransactionRow: View {
  var transaction: FinanceTransaction
  /// For lists that are not already split by day.
  var showsDate = false

  var body: some View {
    let tint = Tint(name: transaction.category)
    HStack(spacing: 12) {
      Image(systemName: transaction.symbol)
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(tint.ink)
        .frame(width: 40, height: 40)
        .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
        .accessibilityHidden(true)
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(transaction.merchant)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(1)
          Text(detail)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .lineLimit(1)
        }
      } amount: {
        Text(transaction.displayAmount)
          .font(SureTheme.bodyStrong)
          .monospacedDigit()
          .foregroundStyle(transaction.kind == .income ? SureTheme.positive : SureTheme.text)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private var detail: String {
    var parts = [transaction.category]
    if transaction.detail.isPending { parts.append(String(localized: "Pending")) }
    if showsDate { parts.append(FinanceFormatters.monthAndDay(transaction.date)) }
    return parts.joined(separator: " · ")
  }
}

extension FinanceTransaction {
  /// The signed amount as lists and the detail screen show it: money in
  /// carries a plus sign.
  var displayAmount: String {
    let formatted = FinanceFormatters.currency(signedAmount)
    return kind == .income && amount.minorUnits > 0 ? "+\(formatted)" : formatted
  }
}
