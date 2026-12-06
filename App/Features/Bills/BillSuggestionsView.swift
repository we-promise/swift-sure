import SwiftUI

/// Repeating payments Sure has noticed but nobody has confirmed.
struct BillSuggestionsView: View {
  var store: BillsStore

  private var bills: [Bill] { store.snapshot?.suggestions ?? [] }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        Text(bills.isEmpty
          ? "Nothing left to review."
          : "Sure noticed these repeat. Track one and it joins your bills.")
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
        if let error = store.actionError { Notice(error) }
        VStack(spacing: 0) {
          ForEach(Array(bills.enumerated()), id: \.element.id) { index, bill in
            if index > 0 { RowRule(inset: .tile) }
            HStack(spacing: 0) {
              NavigationLink {
                BillDetailView(store: store, bill: bill, status: nil)
              } label: {
                BillRow(bill: bill, line: bill.isMonthly
                  ? bill.monthlyLine
                  : String(localized: "Next expected \(FinanceFormatters.monthAndDay(bill.nextExpectedDate))"))
              }
              .buttonStyle(RowButtonStyle())
              Button("Track") {
                Task { await store.setTracked(true, bill) }
              }
              .buttonStyle(PillButtonStyle())
              .disabled(store.changing.contains(bill.id))
              .accessibilityLabel("Track \(bill.name)")
              .padding(.trailing, 12)
            }
          }
        }
        .rowGroup()
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Suggested")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
  }
}
