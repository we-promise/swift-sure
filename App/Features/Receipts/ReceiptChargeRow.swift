import SwiftUI

struct ReceiptChargeRow: View {
  enum Layout {
    case transaction
    case comparison(String?, Date)
    case day(String?)
  }

  let charge: FinanceTransaction
  var layout: Layout = .transaction
  var selected: Bool?
  @Environment(\.accountNames) private var accountNames
  @Environment(\.receiptAccountKinds) private var kinds
  @Environment(\.calendar) private var calendar
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    let lines = description
    HStack(spacing: 12) {
      if !textSize.isAccessibilitySize { tile }
      NameAmount {
        VStack(alignment: .leading, spacing: 3) {
          Text(lines.title)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
            .accessibilityLabel(lines.spokenTitle)
          if !lines.detail.isEmpty {
            Text(lines.detail).font(SureTheme.small).foregroundStyle(SureTheme.muted)
          }
          if let statement = charge.detail.statementDescription, !statement.isEmpty, statement != charge.merchant {
            PrivateProse(statement, font: SureTheme.small, color: SureTheme.muted)
          }
        }
      } amount: {
        Text(charge.displayAmount).font(SureTheme.smallStrong).foregroundStyle(SureTheme.muted)
      }
      if let selected {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 21, weight: selected ? .semibold : .light))
          .foregroundStyle(selected ? SureTheme.primary : SureTheme.muted)
          .accessibilityHidden(true)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 13)
    .background(selected == true ? SureTheme.raised : .clear)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private var tile: some View {
    let kind = kinds[charge.accountID]
    let color: Color = switch kind {
    case .cash: SureTheme.bankTile
    case .credit: SureTheme.creditTile
    default: SureTheme.raised
    }
    return SureSymbol(kind?.symbol ?? "wallet.pass", size: 19)
      .foregroundStyle(kind == .cash || kind == .credit ? Color.white : SureTheme.text)
      .frame(width: 40, height: 30)
      .background(color, in: .rect(cornerRadius: 6))
      .accessibilityHidden(true)
  }

  private var description: (title: String, detail: String, spokenTitle: String) {
    let date = FinanceFormatters.fullDate(charge.date)
    let account = charge.detail.accountName ?? accountNames[charge.accountID]
    let pending = charge.detail.isPending ? String(localized: "Pending") : nil
    let title: String
    let spokenTitle: String
    let details: [String?]
    switch layout {
    case .day(let merchant):
      if merchant?.localizedCaseInsensitiveCompare(charge.merchant) == .orderedSame, let account {
        title = account
        details = [charge.detail.statementDescription == nil ? charge.category : nil, pending]
        spokenTitle = "\(account), \(charge.merchant), \(date)"
      } else {
        title = charge.merchant
        details = [account, pending]
        spokenTitle = "\(charge.merchant), \(date)"
      }
    case .comparison(let merchant, let saved) where merchant?.localizedCaseInsensitiveCompare(charge.merchant) == .orderedSame:
      let inYear = charge.date.year == calendar.component(.year, from: saved)
      title = inYear ? FinanceFormatters.shortDayHeading(charge.date) : date
      details = [account, pending]
      spokenTitle = "\(charge.merchant), \(date)"
    default:
      title = charge.merchant
      details = [account, date, pending]
      spokenTitle = title
    }
    return (title, details.compactMap { $0 }.joined(separator: " · "), spokenTitle)
  }
}
