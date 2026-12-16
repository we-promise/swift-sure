import SwiftUI

struct ReceiptDetailView: View {
  let store: ReceiptStore
  let id: Receipt.ID
  let review: ReceiptReview
  @Environment(\.receiptActivity) private var activity
  @Environment(\.dismiss) private var dismiss
  @Environment(\.hidesAmounts) private var hidden
  @Environment(\.calendar) private var calendar
  private var suggestions: [FinanceTransaction] { review.matches[id] ?? [] }
  @State private var removing = false
  @State private var dismissingMatches = false
  @State private var busy = false
  @State private var error: String?

  var body: some View {
    if let receipt = store.receipts.first(where: { $0.id == id }) {
      let printed = review.printed[id] ?? receipt.printed
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if let error { Notice(error) }
          original(receipt, printed: printed)
          if let source = review.source(for: id) {
            Text(source == .visionAndModel ? "Read with Vision and Apple Intelligence" : "Read with Apple Vision")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .padding(.horizontal, 4)
          }
          if receipt.filing == .inbox {
            if let activity {
              ReceiptMatches(receipt: receipt, printed: printed, activity: activity, review: review,
                suggestions: ReceiptChargeList.nearest(suggestions, to: receipt.savedAt, calendar: calendar)) {
                  file(receipt, as: $0)
                }
                .id(activity.connectionID)
            } else {
              Button("File without linking") { file(receipt, as: .filed) }
                .buttonStyle(SheetButtonStyle(fill: SureTheme.primary, ink: SureTheme.onPrimary))
            }
          } else {
            filed(receipt)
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
      .navigationTitle(receipt.filing == .inbox && activity != nil ? "Review receipt" : "Receipt")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Menu("Receipt actions", systemImage: "ellipsis") {
            if receipt.filing == .inbox, let activity {
              if suggestions.count == 1 {
                Button("Dismiss suggestion", systemImage: "xmark") {
                  change { try await store.dismissSuggestions(receipt, activity: activity) }
                }
              } else if suggestions.count > 1 {
                Button("Dismiss all \(suggestions.count) suggestions", systemImage: "xmark") {
                  dismissingMatches = true
                }
              }
              Button("File without linking", systemImage: "archivebox") { file(receipt, as: .filed) }
              Divider()
            }
            Button("Delete receipt", systemImage: "trash", role: .destructive) { removing = true }
          }
          .disabled(busy)
        }
      }
      .sheet(isPresented: $removing) {
        ConfirmSheet(title: "Delete receipt?", message: "This removes the copy on this device. Your transactions stay unchanged.", action: "Delete") {
          file(receipt, as: nil)
        }
      }
      .sheet(isPresented: $dismissingMatches) {
        ConfirmSheet(title: "Dismiss all \(suggestions.count) suggestions?",
                     message: "This moves the receipt to Unmatched. New charges can still match.",
                     action: "Dismiss all", isDestructive: false) {
          if let activity { change { try await store.dismissSuggestions(receipt, activity: activity) } }
        }
      }
    }
  }

  @ViewBuilder
  private func filed(_ receipt: Receipt) -> some View {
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

  @ViewBuilder
  private func original(_ receipt: Receipt, printed: ReceiptPrint?) -> some View {
    if hidden {
      VStack(alignment: .leading, spacing: 12) {
        ReceiptSummary(receipt: receipt, printed: printed)
        Label("Turn off Hide amounts to see the receipt.", systemImage: "eye.slash")
          .foregroundStyle(SureTheme.muted).font(SureTheme.small)
      }
      .cardSurface()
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
            .frame(width: 72, height: 98)
            .clipShape(.rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(SureTheme.rule))
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 8) {
            ReceiptSummary(receipt: receipt, printed: printed)
            HStack(spacing: 5) {
              Text("View original").font(SureTheme.smallStrong).foregroundStyle(SureTheme.text)
              DisclosureChevron()
            }
          }
        }
        .padding(16)
        .rowGroup()
        .accessibilityElement(children: .combine)
      }
      .buttonStyle(.plain)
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

struct ReceiptSummary: View {
  let receipt: Receipt
  let printed: ReceiptPrint?

  var compact = false

  var body: some View {
    Group {
      if compact {
        NameAmount {
          VStack(alignment: .leading, spacing: 3) {
            merchant
            saved
          }
        } amount: {
          total.font(SureTheme.bodyStrong)
        }
      } else {
        VStack(alignment: .leading, spacing: 3) {
          merchant
          total.font(SureTheme.figure).lineLimit(1).minimumScaleFactor(0.6).amountPrivacy()
          saved
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .foregroundStyle(SureTheme.text)
    .accessibilityElement(children: .combine)
  }

  private var merchant: some View {
    Text(printed?.merchant ?? (receipt.isPDF ? String(localized: "PDF receipt") : String(localized: "Photo receipt")))
      .font(SureTheme.bodyStrong)
  }

  private var saved: some View {
    Text("Saved \(receipt.savedAt.formatted(date: .abbreviated, time: .omitted))")
      .font(SureTheme.small).foregroundStyle(SureTheme.muted)
  }

  @ViewBuilder
  private var total: some View {
    if let total = printed?.total {
      Text(total).accessibilityLabel("Receipt total \(total)")
    }
  }
}
