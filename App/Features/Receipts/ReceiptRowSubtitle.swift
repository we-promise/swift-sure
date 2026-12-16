import SwiftUI

struct ReceiptRowSubtitle: View {
  let row: ReceiptInbox.Row
  let filter: ReceiptInbox.Filter
  let today: Date
  @Environment(\.calendar) private var calendar
  @Environment(\.accountNames) private var names
  @Environment(\.receiptAccountKinds) private var kinds

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) {
        date
        if !showsPill { Text("·").accessibilityHidden(true) }
        detail
      }
      .fixedSize(horizontal: true, vertical: false)
      VStack(alignment: .leading, spacing: 3) {
        date
        detail
      }
    }
    .font(SureTheme.font(13, relativeTo: .subheadline))
    .foregroundStyle(SureTheme.muted)
  }

  private var date: Text {
    if filter == .filed, let charge = row.transaction {
      let inYear = charge.date.year == calendar.component(.year, from: today)
      let day = inYear ? FinanceFormatters.monthAndDay(charge.date) : FinanceFormatters.fullDate(charge.date)
      return Text(day).accessibilityLabel("Transaction date \(day)")
    }
    let saved = row.receipt.savedAt
    let inYear = calendar.isDate(saved, equalTo: today, toGranularity: .year)
    let day = saved.formatted(inYear ? .dateTime.month().day() : .dateTime.month().day().year())
    return Text(day).accessibilityLabel("Saved \(day)")
  }

  private var showsPill: Bool {
    row.matchCount > 1 || (filter == .all && row.status == .review)
  }

  @ViewBuilder
  private var detail: some View {
    if row.failed {
      Text("Could not read")
    } else if row.checking {
      Text("Checking")
    } else if showsPill {
      let multiple = row.matchCount > 1
      caption(multiple ? "square.stack.3d.up" : "link",
              multiple ? String(localized: "\(row.matchCount.formatted()) matches") : row.status.title,
              tint: multiple ? SureTheme.warning : SureTheme.receiptReview)
        .font(SureTheme.font(13, .semibold, relativeTo: .subheadline))
        .foregroundStyle(multiple ? SureTheme.warning : SureTheme.receiptReview)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(multiple ? SureTheme.receiptChoiceFill : SureTheme.receiptReviewFill, in: .capsule)
    } else if filter == .unmatched {
      let days = row.daysSinceCapture(on: today, calendar: calendar)
      caption("clock", days == 0 ? String(localized: "Saved today")
              : days == 1 ? String(localized: "1 day ago") : String(localized: "\(days) days ago"))
    } else if filter == .filed {
      if case .linked = row.receipt.filing {
        caption("link", account ?? String(localized: "Linked"), tint: SureTheme.positive)
      } else {
        caption("archivebox", String(localized: "No link"))
      }
    } else if filter == .review, let charge = row.transaction {
      caption(kinds[charge.accountID]?.symbol ?? "link", account ?? String(localized: "1 match"))
    } else if row.status == .filed {
      caption("checkmark", row.status.title, tint: SureTheme.positive)
    } else {
      caption("clock", row.status.title)
    }
  }

  private var account: String? {
    guard let charge = row.transaction else { return nil }
    return charge.detail.accountName ?? names[charge.accountID]
  }

  private func caption(_ symbol: String, _ text: String, tint: Color = SureTheme.muted) -> some View {
    HStack(spacing: 4) {
      SureSymbol(symbol, size: 13)
        .foregroundStyle(tint)
        .accessibilityHidden(true)
      Text(text)
    }
  }
}
