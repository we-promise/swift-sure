import SwiftUI

/// Everything known about one transaction, and the others like it.
struct TransactionDetailView: View {
  @Environment(\.accountNames) private var accountNames
  var transaction: FinanceTransaction
  /// The list the transaction was opened from, to find others like it.
  var siblings: [FinanceTransaction]

  var body: some View {
    let others = TransactionFacts.others(like: transaction, in: siblings)
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        facts
        if let notes = transaction.detail.notes {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Notes")
            Text(notes)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .cardSurface()
          }
        }
        if !others.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Also at \(transaction.merchant)")
            TransactionRows(transactions: others, siblings: siblings, showsDate: true)
          }
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Transaction")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
  }

  private var summary: some View {
    let tint = Tint(name: transaction.category)
    return VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: transaction.symbol)
          .font(SureTheme.glyph)
          .foregroundStyle(tint.ink)
          .frame(width: 40, height: 40)
          .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(transaction.merchant)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
            .textSelection(.enabled)
          Text(transaction.kind == .income ? "Money in" : "Money out")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      MoneyText(
        amount: transaction.displayAmount,
        color: transaction.kind == .income ? SureTheme.positive : SureTheme.text
      )
      if transaction.detail.isPending {
        Text("Pending. The amount can still change until it settles.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  private var facts: some View {
    let facts = TransactionFacts(
      transaction: transaction, accountName: accountNames[transaction.accountID]
    ).facts
    return VStack(spacing: 14) {
      ForEach(Array(facts.enumerated()), id: \.element.id) { index, fact in
        if index > 0 { RowRule() }
        factRow(fact)
      }
    }
    .cardSurface()
  }

  /// A label with its value. A long value wraps under the label's line
  /// instead of squeezing it.
  private func factRow(_ fact: TransactionFacts.Fact) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 16) {
      Text(fact.label)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.muted)
      Spacer(minLength: 0)
      Text(fact.value)
        .font(SureTheme.bodyStrong)
        .foregroundStyle(SureTheme.text)
        .multilineTextAlignment(.trailing)
        .textSelection(.enabled)
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }
}

extension EnvironmentValues {
  /// Every account the app knows by identifier, for a transaction that
  /// carries only its account's identifier.
  @Entry var accountNames: [UUID: String] = [:]
}
