import SwiftUI

/// One bill: its letter tile, name, a line on where it stands, and the amount.
struct BillRow: View {
  var bill: Bill
  var line: String
  var lineColor: Color = SureTheme.muted
  /// What was really paid, when that is known.
  var amount: String?

  init(bill: Bill, line: String) {
    self.bill = bill
    self.line = line
  }

  init(status: BillStatus) {
    bill = status.bill
    var text = status.line
    if case .due = status.state, status.bill.autopay {
      text += " · " + String(localized: "Autopay")
    }
    line = text
    lineColor = status.isLate ? SureTheme.warning : SureTheme.muted
    if case .paid(let payment) = status.state { amount = payment.displayAmount }
  }

  var body: some View {
    HStack(spacing: 12) {
      LetterTile(name: bill.name, tint: Tint(name: bill.name))
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text(bill.name)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(1)
          Text(line)
            .font(SureTheme.small)
            .foregroundStyle(lineColor)
            .lineLimit(1)
        }
      } amount: {
        Text(amount ?? bill.displayAmount)
          .font(SureTheme.bodyStrong)
          .monospacedDigit()
          .foregroundStyle(bill.isIncome ? SureTheme.positive : SureTheme.text)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
