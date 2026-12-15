import SwiftUI

struct ReceiptsView: View {
  let store: ReceiptStore
  @State private var inbox: ReceiptInbox

  init(store: ReceiptStore, filter: ReceiptInbox.Filter = .all) {
    self.store = store
    _inbox = State(initialValue: ReceiptInbox(filter: filter))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if store.loadFailed {
        Notice(String(localized: "Sure could not open the receipt inbox.")) {
          await store.load()
          store.refreshMatches()
        }
      } else if !store.loaded {
        LoadingLines(label: "Loading receipts", style: .rows).cardSurface()
      } else {
        let result = inbox.results(store.receipts.map { ReceiptInbox.Row($0, review: store.review) })
        ReceiptInboxControls(inbox: $inbox, count: result.items.count, reviewCount: result.reviewCount,
                             dates: store.receipts.map(\.savedAt))
        ScrollView {
          VStack(alignment: .leading, spacing: SureTheme.gap) {
            if result.items.isEmpty {
              Text(emptyMessage)
                .font(SureTheme.small)
                .foregroundStyle(SureTheme.muted)
                .padding(.horizontal, 4)
              if inbox.period != nil || !inbox.search.isEmpty {
                Button("Clear filters") {
                  inbox.search = ""
                  inbox.period = nil
                }
                .font(SureTheme.smallStrong)
                .foregroundStyle(SureTheme.text)
              }
            } else {
              ReceiptRows(store: store, rows: result.items, filter: inbox.filter)
            }
            Label("Sure keeps receipts on this device.", systemImage: "lock")
              .font(SureTheme.small)
              .foregroundStyle(SureTheme.muted)
              .padding(.horizontal, 4)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.bottom, SureTheme.gap)
        }
        .id(inbox)
        .scrollDismissesKeyboard(.interactively)
      }
    }
    .frame(maxWidth: 640, maxHeight: .infinity, alignment: .topLeading)
    .frame(maxWidth: .infinity)
    .padding(.horizontal, SureTheme.margin)
    .screenBackground()
    .navigationTitle("Receipts")
    .navigationBarTitleDisplayMode(.inline)
    .modifier(ReceiptCapture(store: store, placement: .inbox))
    .searchButton(text: $inbox.search, prompt: "Merchant, amount or date")
    .task {
      await store.load()
      if !store.review.failures.isEmpty { store.refreshMatches() }
    }
  }

  private var emptyMessage: String {
    if inbox.period != nil || !inbox.search.isEmpty { return String(localized: "No receipts match these filters.") }
    switch inbox.filter {
    case .all: return String(localized: "Scan a receipt or import a photo or PDF.")
    case .review: return String(localized: "No matches to review.")
    case .unmatched: return String(localized: "No unmatched receipts.")
    case .filed: return String(localized: "No filed receipts yet.")
    }
  }
}

struct ReceiptRows: View {
  let store: ReceiptStore
  let rows: [ReceiptInbox.Row]
  var filter: ReceiptInbox.Filter = .all
  @Environment(\.accountNames) private var accountNames

  var body: some View {
    LazyVStack(spacing: 0) {
      ForEach(rows) { row in
        VStack(spacing: 0) {
          if row.id != rows.first?.id { RowRule(inset: .tile) }
          NavigationLink {
            ReceiptDetailView(store: store, id: row.id, review: store.review)
          } label: {
            HStack(spacing: 12) {
              ReceiptImage(store: store, receipt: row.receipt, pixels: 150)
                .frame(width: 40, height: 48)
                .background(SureTheme.raised, in: .rect(cornerRadius: 6))
                .clipShape(.rect(cornerRadius: 6))
                .accessibilityHidden(true)
              NameAmount {
                VStack(alignment: .leading, spacing: 3) {
                  Text(row.title).font(SureTheme.body).foregroundStyle(SureTheme.text)
                  subtitle(row)
                }
              } amount: {
                if let total = row.total {
                  Text(total).font(SureTheme.bodyStrong).foregroundStyle(SureTheme.text)
                }
              }
              DisclosureChevron()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
          }
          .buttonStyle(RowButtonStyle())
          .accessibilityIdentifier("receipt-row")
        }
      }
    }
    .rowGroup()
  }

  private func subtitle(_ row: ReceiptInbox.Row) -> some View {
    let date = row.receipt.savedAt.formatted(.dateTime.month().day().year())
    let description: Text
    if row.failed {
      description = Text("Could not read")
    } else if row.checking {
      description = Text("Checking")
    } else if filter != .all, let charge = row.transaction,
              let account = charge.detail.accountName ?? accountNames[charge.accountID] {
      description = Text(account)
    } else if row.multiple {
      description = Text("Multiple matches")
    } else {
      description = Text(row.status.title)
    }
    return (Text(date + " · ") + description
      .font(row.status == .review ? SureTheme.smallStrong : SureTheme.small)
      .foregroundColor(row.status == .review ? SureTheme.positive : SureTheme.muted))
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
  }
}
