import SwiftUI

struct ReceiptMatches: View {
  let receipt: Receipt
  let printed: ReceiptPrint?
  let activity: ReceiptActivity
  let review: ReceiptReview
  let suggestions: [FinanceTransaction]
  let confirm: (Receipt.Filing) -> Void

  @State private var selected: FinanceTransaction?
  @State private var picker: ReceiptChargeList.Scope?
  private let previewLimit = 3

  var body: some View {
    let failed = review.failures.contains(receipt.id)
    let choice = selected ?? (suggestions.count == 1 ? suggestions.first : nil)
    VStack(alignment: .leading, spacing: SureTheme.gap) {
      if review.matches[receipt.id] == nil && !failed {
        LoadingLines(count: 2, label: "Looking for matches", style: .rows).cardSurface()
      } else {
        if let selected, !suggestions.prefix(previewLimit).contains(selected) {
          SectionHeading(title: "Selected transaction") {
            Button("Reset") { self.selected = nil }
              .font(SureTheme.smallStrong).foregroundStyle(SureTheme.text)
              .frame(minWidth: 44, minHeight: 44)
          }
          ReceiptChargeRow(charge: selected).rowGroup()
        } else if suggestions.count > 1 {
          alternatives
        } else if let charge = suggestions.first {
          heading("Suggested match", explanation: "The merchant and amount appear on the receipt.")
          ReceiptChargeRow(charge: charge).rowGroup()
        } else {
          Text(failed
            ? "Sure could not read the receipt. Choose a transaction yourself."
            : "No match in recent expenses. Leave it here until the charge appears.")
            .font(SureTheme.small).foregroundStyle(SureTheme.muted)
        }

        if choice != nil || !suggestions.isEmpty {
          VStack(spacing: 8) {
            Button("Confirm match") {
              if let choice, let link = review.currentLink(for: choice, activity: activity) { confirm(link) }
            }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary,
                                          disabledColors: (SureTheme.track, SureTheme.muted)))
            .disabled(choice.flatMap { review.currentLink(for: $0, activity: activity) } == nil)
            Button("Find another transaction") { picker = .all }
              .font(SureTheme.smallStrong)
              .foregroundStyle(SureTheme.text)
              .frame(maxWidth: .infinity, minHeight: 44)
            Label("Matches stay on this device.", systemImage: "lock")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
          }
        } else if !review.expenses.isEmpty {
          Button("Choose a transaction") { picker = .all }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
        }
      }
    }
    .sheet(item: $picker) { scope in
      ReceiptChargePicker(receipt: receipt, printed: printed, suggestions: suggestions, expenses: review.expenses,
                          selected: choice, choose: { selected = $0 }, list: ReceiptChargeList(scope: scope))
    }
    .onChange(of: review.expenses) {
      picker = nil
      if let selected, review.currentLink(for: selected, activity: activity) == nil { self.selected = nil }
    }
  }

  private func heading(_ title: LocalizedStringKey, explanation: LocalizedStringKey) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      SectionHeading(title)
      Text(explanation).font(SureTheme.small).foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    }
  }

  private var alternatives: some View {
    VStack(alignment: .leading, spacing: 12) {
      heading("\(suggestions.count) possible matches", explanation: "Choose the charge. Closest dates appear first.")
      VStack(spacing: 0) {
        ForEach(suggestions.prefix(previewLimit)) { charge in
          if charge.id != suggestions.first?.id { RowRule(inset: .tile) }
          Button { selected = charge } label: {
            ReceiptChargeRow(charge: charge, layout: .comparison(printed?.merchant, receipt.savedAt),
                             selected: selected == charge)
          }
          .buttonStyle(RowButtonStyle())
          .accessibilityAddTraits(selected == charge ? .isSelected : [])
          .accessibilityIdentifier("receipt-suggestion")
        }
        if suggestions.count > previewLimit {
          RowRule(inset: .text)
          Button { picker = .suggested } label: {
            HStack {
              Text("See all \(suggestions.count) matches").font(SureTheme.smallStrong)
              Spacer()
              DisclosureChevron()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .foregroundStyle(SureTheme.text)
            .contentShape(.rect)
          }
          .buttonStyle(RowButtonStyle())
        }
      }
      .rowGroup()
    }
  }
}
