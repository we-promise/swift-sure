import SwiftUI

/// The family's full data exports: ask Sure for one, wait while it is
/// prepared, then download it and hand it to the share sheet.
struct ExportsView: View {
  @Environment(\.exportsStore) private var store
  var hasSyncAccess: Bool

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          Text("An export is one file with everything your household keeps in Sure. It is prepared on your Sure server, then downloaded here to share or save.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
          if let error = store.actionError { Notice(error) }
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 3, label: "Loading exports…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let exports):
            content(exports, store: store)
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to export everything you keep in Sure.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Exports")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if let store {
        ToolbarItem(placement: .primaryAction) {
          Button("New export", systemImage: "plus") {
            Task { await store.requestExport() }
          }
          .disabled(store.isRequesting || store.unfinished != nil)
        }
      }
    }
    .task {
      guard let store else { return }
      if store.state == .idle { await store.load() }
      // Pick up an export that was already being prepared.
      if store.watching == nil, let pending = store.unfinished { await store.watch(pending.id) }
    }
    .refreshable { await store?.load() }
    .onDisappear {
      // Nothing is asked, and no file is kept, once the screen is left.
      store?.stopWatching()
      Task { await store?.discardFile() }
    }
  }

  @ViewBuilder
  private func content(_ exports: [DataExport], store: ExportsStore) -> some View {
    if exports.isEmpty {
      Text(store.isRequesting ? "Asking Sure for an export…" : "No exports yet. Ask for one with the plus.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    } else {
      VStack(spacing: 0) {
        ForEach(Array(exports.enumerated()), id: \.element.id) { index, export in
          if index > 0 { RowRule(inset: .tile) }
          ExportRow(export: export, store: store)
        }
      }
      .rowGroup()
      if store.gaveUpWatching {
        Text("Sure is still preparing the export. Pull down to check again.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .padding(.horizontal, 4)
      }
    }
  }
}

private struct ExportRow: View {
  var export: DataExport
  var store: ExportsStore

  var body: some View {
    HStack(spacing: 12) {
      SureSymbol("archivebox")
        .foregroundStyle(SureTheme.muted)
        .frame(width: 40, height: 40)
        .background(SureTheme.raised, in: .circle)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(export.createdAt.formatted(date: .abbreviated, time: .shortened))
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
        Text(ExportText.status(export))
          .font(SureTheme.small)
          .foregroundStyle(export.status == .failed ? SureTheme.negative : SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      action
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
  }

  @ViewBuilder
  private var action: some View {
    if let file = store.file, file.exportID == export.id {
      ShareLink(item: file.url) {
        Text("Share")
      }
      .buttonStyle(PillButtonStyle())
      .accessibilityLabel("Share the export")
    } else if store.downloading == export.id {
      Text("Downloading…")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
    } else if export.isDownloadable {
      Button("Download") {
        Task { await store.download(export) }
      }
      .buttonStyle(PillButtonStyle())
      .disabled(store.downloading != nil)
      .accessibilityLabel("Download the export")
    }
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: exports come from Sure.
  @Entry var exportsStore: ExportsStore? = nil
}
