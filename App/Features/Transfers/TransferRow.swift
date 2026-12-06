import SwiftUI

/// One transfer: where the money left, where it arrived, when and how much.
struct TransferRow: View {
  /// The words of a row, kept apart from the view so they can be tested.
  struct Model: Equatable, Identifiable {
    var id: UUID
    var from: String
    var to: String
    var line: String
    var amount: String

    init(_ transfer: MatchedTransfer) {
      id = transfer.id
      from = transfer.outflow.accountName
      to = transfer.inflow.accountName
      let kind: String? = switch transfer.kind {
      case .transfer: nil
      case .liabilityPayment: String(localized: "Card payment")
      case .loanPayment: String(localized: "Loan payment")
      }
      line = [FinanceFormatters.monthAndDay(transfer.date), kind, transfer.notes]
        .compactMap { $0 }
        .joined(separator: " · ")
      amount = FinanceFormatters.currency(transfer.amount)
    }

    /// A pair that is not a transfer has no amount of its own: the row shows
    /// what left the first account.
    init(_ rejected: RejectedTransfer) {
      id = rejected.id
      from = rejected.outflow.accountName
      to = rejected.inflow.accountName
      line = [FinanceFormatters.monthAndDay(rejected.outflow.date), rejected.outflow.name]
        .joined(separator: " · ")
      amount = rejected.outflow.signedAmount.magnitude.map { FinanceFormatters.currency($0) } ?? ""
    }
  }

  var model: Model

  var body: some View {
    HStack(spacing: 12) {
      SureSymbol("arrow.left.arrow.right")
        .foregroundStyle(SureTheme.muted)
        .frame(width: 40, height: 40)
        .background(SureTheme.raised, in: .circle)
        .accessibilityHidden(true)
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          Text("\(model.from) to \(model.to)")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(2)
          Text(model.line)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .lineLimit(2)
        }
      } amount: {
        Text(model.amount)
          .font(SureTheme.bodyStrong)
          .foregroundStyle(SureTheme.text)
          .monospacedDigit()
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .accessibilityElement(children: .combine)
  }
}
