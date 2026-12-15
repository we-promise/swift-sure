import SwiftUI

struct ReceiptDetailView: View {
  let store: ReceiptStore
  let id: Receipt.ID
  @Environment(\.receiptActivity) private var activity
  @Environment(\.dismiss) private var dismiss
  @Environment(\.hidesAmounts) private var hidden
  let review: ReceiptReview
  private var suggestions: [FinanceTransaction] { review.matches[id] ?? [] }
  private var expenses: [FinanceTransaction] { review.expenses }
  private var readFailed: Bool { review.failures.contains(id) }
  @State private var removing = false
  @State private var busy = false
  @State private var error: String?
  @State private var height: CGFloat = 360
  @State private var choosing = false
  @State private var selected: FinanceTransaction?

  var body: some View {
    if let receipt = store.receipts.first(where: { $0.id == id }) {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if let error { Notice(error) }
          original(receipt)
          if receipt.filing == .inbox {
            if activity != nil {
              matches
              if !suggestions.isEmpty, !choosing, let activity {
                Button(suggestions.count == 1 ? "Dismiss suggestion" : "Dismiss suggestions") {
                  change { try await store.dismissSuggestions(receipt, activity: activity) }
                }
                .font(SureTheme.smallStrong)
                .foregroundStyle(SureTheme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
              }
            }
            Button("File without linking") { file(receipt, as: .filed) }
              .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
          } else {
            if case .linked(let key) = receipt.filing {
              if let charge = review.linked[key] {
                SectionHeading("Linked transaction")
                ReceiptChargeRow(charge: charge).rowGroup()
              } else {
                Text("Linked on this device. The charge is outside the available transactions.")
                  .font(SureTheme.small)
                  .foregroundStyle(SureTheme.muted)
              }
            }
            Button("Return to inbox") { file(receipt, as: .inbox) }
              .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
            if case .linked = receipt.filing {
              Text("Returning this receipt to the inbox removes its link.")
                .font(SureTheme.small).foregroundStyle(SureTheme.muted)
            }
          }
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.bottom, SureTheme.gap)
        .disabled(busy)
      }
      .screenBackground()
      .onAppear { store.prioritize(id) }
      .navigationTitle(suggestions.isEmpty ? "Receipt" : "Review match")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button("Delete receipt", systemImage: "trash") { removing = true }
            .disabled(busy)
        }
      }
      .sheet(isPresented: $removing) {
        ConfirmSheet(title: "Delete receipt?", message: "This removes the copy on this device. Your transactions stay unchanged.", action: "Delete") {
          file(receipt, as: nil)
        }
      }
      .sheet(item: $selected) { charge in
        if let key = activity?.link(for: charge) {
          VStack(spacing: 16) {
            Text("Link this receipt?").font(SureTheme.section)
            ReceiptChargeRow(charge: charge).rowGroup()
            Text("Only this device keeps the link.")
              .font(SureTheme.small).foregroundStyle(SureTheme.muted)
            Button("Link receipt") {
              selected = nil
              file(receipt, as: key)
            }
            .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
            Button("Cancel") { selected = nil }
              .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
          }
          .padding(24)
          .sheetHeight($height)
        }
      }
    }
  }

  @ViewBuilder
  private func original(_ receipt: Receipt) -> some View {
    if hidden {
      Label("Turn off Hide amounts to see the receipt.", systemImage: "eye.slash")
        .foregroundStyle(SureTheme.muted).font(SureTheme.small).cardSurface()
    } else {
      NavigationLink {
        ScrollView {
          LazyVStack(spacing: SureTheme.gap) {
            ForEach(0..<receipt.pages, id: \.self) { page in
              ReceiptImage(store: store, receipt: receipt, page: page, pixels: 2400)
            }
          }
          .padding(.horizontal, SureTheme.margin)
        }
        .screenBackground()
        .navigationTitle("Original receipt")
        .navigationBarTitleDisplayMode(.inline)
      } label: {
        HStack(spacing: 16) {
          ReceiptImage(store: store, receipt: receipt, pixels: 400)
            .frame(width: 82, height: 108)
          VStack(alignment: .leading, spacing: 4) {
            Text("View original").font(SureTheme.bodyStrong).foregroundStyle(SureTheme.text)
            Text(receipt.savedAt, format: .dateTime.month().day().year().hour().minute())
              .font(SureTheme.small).foregroundStyle(SureTheme.muted)
          }
          Spacer()
          DisclosureChevron()
        }
        .cardSurface()
      }
      .buttonStyle(.plain)
    }
  }

  @ViewBuilder
  private var matches: some View {
    if review.matches[id] == nil && !readFailed {
      LoadingLines(count: 2, label: "Looking for matches", style: .rows).cardSurface()
    } else {
      if choosing || !suggestions.isEmpty {
        SectionHeading(choosing ? "Recent expenses" : "Suggested matches")
        if !choosing {
          Text("The merchant and amount appear on the receipt. Tap a charge to review it.")
            .font(SureTheme.small).foregroundStyle(SureTheme.muted)
        }
        let charges = choosing ? expenses : suggestions
        LazyVStack(spacing: 0) {
          ForEach(charges) { charge in
            if charge.id != charges.first?.id { RowRule(inset: .text) }
            Button { selected = charge } label: { ReceiptChargeRow(charge: charge) }
              .buttonStyle(RowButtonStyle())
          }
        }
        .rowGroup()
      } else {
        Text(readFailed
          ? "Sure could not read the receipt. Choose a transaction yourself."
          : "No match in recent expenses. Leave it here until the charge appears.")
          .font(SureTheme.small).foregroundStyle(SureTheme.muted)
      }
      if !expenses.isEmpty && !choosing {
        Button("Choose a transaction") { choosing = true }
          .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
      }
    }
  }

  private func file(_ receipt: Receipt, as filing: Receipt.Filing?) {
    change {
      if let filing { try await store.file(receipt, as: filing) }
      else { try await store.delete(receipt) }
    }
  }

  private func change(_ operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    Task {
      defer { busy = false }
      do {
        try await operation()
        dismiss()
      } catch {
        self.error = String(localized: "Sure could not change this receipt. Try again.")
      }
    }
  }
}

private struct ReceiptChargeRow: View {
  let charge: FinanceTransaction
  @Environment(\.accountNames) private var accountNames

  var body: some View {
    NameAmount {
      VStack(alignment: .leading, spacing: 2) {
        Text(charge.merchant).font(SureTheme.body).foregroundStyle(SureTheme.text)
        Text([charge.detail.accountName ?? accountNames[charge.accountID], FinanceFormatters.monthAndDay(charge.date)]
          .compactMap { $0 }.joined(separator: " · "))
          .font(SureTheme.small).foregroundStyle(SureTheme.muted)
      }
    } amount: {
      Text(charge.displayAmount).font(SureTheme.bodyStrong).foregroundStyle(SureTheme.text)
    }
    .padding(16)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}
