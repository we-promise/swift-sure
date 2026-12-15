import SwiftUI

struct ReceiptsView: View {
  let store: ReceiptStore
  var filed = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if store.loadFailed {
          Notice(String(localized: "Sure could not open the receipt inbox.")) { await store.load() }
        } else if !store.loaded {
          LoadingLines(label: "Loading receipts", style: .rows).cardSurface()
        } else {
          let items = filed ? store.filed : store.inbox
          if !filed { SectionHeading("Inbox") }
          if items.isEmpty {
            Text(filed ? "No filed receipts yet." : "Scan a receipt or import a photo or PDF.")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .padding(.horizontal, 4)
          } else {
            ReceiptRows(store: store, receipts: items)
          }
          if !filed {
            NavigationLink {
              ReceiptsView(store: store, filed: true)
            } label: {
              DestinationRow(title: "Filed receipts", detail: "Linked and saved for later", systemImage: "archivebox")
            }
            .buttonStyle(RowButtonStyle())
            .rowGroup()
            Label("Sure keeps receipts on this device.", systemImage: "lock")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .padding(.horizontal, 4)
          }
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle(filed ? "Filed receipts" : "Receipts")
    .navigationBarTitleDisplayMode(.inline)
    .modifier(ReceiptCapture(store: store, placement: .inbox))
    .task { await store.load() }
  }
}

struct ReceiptRows: View {
  let store: ReceiptStore
  let receipts: [Receipt]
  @Environment(\.receiptActivity) private var activity
  @State private var review = ReceiptReview()

  var body: some View {
    LazyVStack(spacing: 0) {
      ForEach(receipts) { receipt in
        if receipt.id != receipts.first?.id { RowRule(inset: .tile) }
        NavigationLink {
          ReceiptDetailView(store: store, id: receipt.id, review: review)
        } label: {
          HStack(spacing: 12) {
            ReceiptImage(store: store, receipt: receipt, pixels: 150)
              .frame(width: 40, height: 48)
              .background(SureTheme.raised, in: .rect(cornerRadius: 6))
              .clipShape(.rect(cornerRadius: 6))
              .accessibilityHidden(true)
            details(for: receipt)
            DisclosureChevron()
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          .contentShape(.rect)
          .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityIdentifier("receipt-row")
      }
    }
    .rowGroup()
    .task(id: receipts) {
      guard receipts.contains(where: { $0.filing == .inbox }) else { return }
      await review.load(receipts, store: store, activity: activity)
    }
  }

  @ViewBuilder
  private func details(for receipt: Receipt) -> some View {
    if let matches = review.matches[receipt.id], let first = matches.first {
      NameAmount {
        VStack(alignment: .leading, spacing: 2) {
          if matches.count == 1 {
            Text(first.merchant).font(SureTheme.body).foregroundStyle(SureTheme.text)
            Text("Suggested match").font(SureTheme.small).foregroundStyle(SureTheme.muted)
          } else {
            Text("Multiple possible charges").font(SureTheme.body).foregroundStyle(SureTheme.text)
            Text(receipt.savedAt, format: .dateTime.month().day().hour().minute())
              .font(SureTheme.small).foregroundStyle(SureTheme.muted)
          }
        }
      } amount: {
        if matches.count == 1 {
          Text(first.displayAmount).font(SureTheme.bodyStrong).foregroundStyle(SureTheme.text)
        }
      }
    } else {
      VStack(alignment: .leading, spacing: 2) {
        Text(receipt.isPDF ? "PDF receipt" : "Photo receipt")
          .font(SureTheme.body).foregroundStyle(SureTheme.text)
        Text(receipt.savedAt, format: .dateTime.month().day().year().hour().minute())
          .font(SureTheme.small).foregroundStyle(SureTheme.muted)
      }
      Spacer(minLength: 4)
    }
  }
}
