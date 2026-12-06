import SwiftUI

/// How Sure's syncing is going: the last sync, each bank connection, and
/// the recent syncs. Nothing here can be changed; Sure syncs by itself.
struct SyncStatusView: View {
  @Environment(\.scenePhase) private var scenePhase
  var store: SyncStatusStore
  /// When each bank feed last synced; shown between the last sync and the list.
  var bankConnections: BankConnectionsStore?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
          VStack(alignment: .leading, spacing: SureTheme.gap) {
            content(now: timeline.date)
          }
        }
        Text("Sure syncs by itself. To start a sync or sign in to a bank again, use Sure on the web.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Sync status")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Refresh", systemImage: "arrow.clockwise") {
          Task { await load() }
        }
      }
    }
    .task(id: scenePhase) {
      guard scenePhase == .active else { return }
      await load()
    }
    .refreshable { await load() }
  }

  private func load() async {
    async let syncs: Void = store.load()
    await bankConnections?.load()
    await syncs
  }

  @ViewBuilder
  private func content(now: Date) -> some View {
    switch store.state {
    case .idle, .loading:
      SectionHeading("Last sync")
      LoadingLines(count: 3, label: "Loading sync status…")
        .cardSurface()
      if let bankConnections { BankConnectionsSection(store: bankConnections) }
    case .failed(let message):
      Notice(message, retry: { await store.load() })
      if let bankConnections { BankConnectionsSection(store: bankConnections) }
    case .unavailable:
      note("This Sure server doesn’t share its sync history with this sign-in.")
      if let bankConnections { BankConnectionsSection(store: bankConnections) }
    case .loaded(let snapshot):
      SectionHeading("Last sync")
      if let latest = snapshot.latest {
        SyncRow(sync: latest, now: now)
          .rowGroup()
      } else {
        note("Sure hasn’t synced yet.")
      }
      if let bankConnections { BankConnectionsSection(store: bankConnections) }
      if !snapshot.recent.isEmpty {
        SectionHeading("Recent syncs")
        VStack(spacing: 0) {
          ForEach(Array(snapshot.recent.enumerated()), id: \.element.id) { index, sync in
            if index > 0 { RowRule(inset: .text) }
            SyncRow(sync: sync, now: now)
          }
        }
        .rowGroup()
        if let more = SyncStatusText.more(total: snapshot.totalCount) {
          Text(more)
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
        }
      }
    }
  }

  private func note(_ text: LocalizedStringKey) -> some View {
    Text(text)
      .font(SureTheme.small)
      .foregroundStyle(SureTheme.muted)
      .frame(maxWidth: .infinity, alignment: .leading)
      .cardSurface()
  }
}

private struct SyncRow: View {
  var sync: SyncRecord
  var now: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(SyncStatusText.title(for: sync))
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.text)
        .lineLimit(1)
      Text(SyncStatusText.detail(for: sync, now: now))
        .font(SureTheme.small)
        .foregroundStyle(sync.needsAttention ? SureTheme.negative : SureTheme.muted)
        .fixedSize(horizontal: false, vertical: true)
      if sync.needsAttention, let message = sync.errorMessage {
        Text(message)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .lineLimit(3)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 56)
    .accessibilityElement(children: .combine)
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: only Sure syncs.
  @Entry var syncStatus: SyncStatusStore? = nil
}
