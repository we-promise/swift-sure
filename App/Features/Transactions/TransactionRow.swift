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
        Text(amount)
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
    guard showsDate else { return transaction.category }
    return "\(transaction.category) · \(FinanceFormatters.monthAndDay(transaction.date))"
  }

  private var amount: String {
    let formatted = FinanceFormatters.currency(transaction.signedAmount)
    return transaction.kind == .income && transaction.amount.minorUnits > 0 ? "+\(formatted)" : formatted
  }
}
