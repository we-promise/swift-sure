import SwiftUI

/// The transfers Sure has matched between accounts, and the pairs someone
/// has said are not transfers. Nothing here can be changed.
struct TransfersView: View {
  @Environment(\.transfersStore) private var store
  var hasSyncAccess: Bool

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 5, label: "Loading transfers…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let snapshot):
            content(snapshot)
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to see money moved between your accounts.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Transfers")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task {
      if store?.state == .idle { await store?.load() }
    }
    .refreshable { await store?.load() }
  }

  @ViewBuilder
  private func content(_ snapshot: TransfersStore.Snapshot) -> some View {
    if snapshot.isEmpty {
      Text("No transfers yet. Sure pairs the two sides when money moves between your accounts.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
    section("Waiting for review", snapshot.pending.map { TransferRow.Model($0) })
    section("Transfers", snapshot.confirmed.map { TransferRow.Model($0) })
    section("Marked as not a transfer", snapshot.rejected.map { TransferRow.Model($0) })
    if !snapshot.pending.isEmpty || !snapshot.rejected.isEmpty {
      Text("Confirm or change these in Sure on the web.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    }
  }

  @ViewBuilder
  private func section(_ title: LocalizedStringKey, _ rows: [TransferRow.Model]) -> some View {
    if !rows.isEmpty {
      SectionHeading(title)
      VStack(spacing: 0) {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
          if index > 0 { RowRule(inset: .tile) }
          TransferRow(model: row)
        }
      }
      .rowGroup()
    }
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: transfers are matched by Sure.
  @Entry var transfersStore: TransfersStore? = nil
}
