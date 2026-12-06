import SwiftUI

/// Every import the Sure server holds, and the way to bring in a new file.
struct ImportsView: View {
  @Environment(\.importsStore) private var store
  var hasSyncAccess: Bool
  @State private var upload: ImportUploadStore?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 4, label: "Loading imports…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let imports):
            content(imports, store: store)
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to bring a file of transactions into Sure.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Imports")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if let store {
        ToolbarItem(placement: .primaryAction) {
          Button("Import a file", systemImage: "square.and.arrow.down") { upload = store.makeUpload() }
        }
      }
    }
    .sheet(item: $upload) { upload in
      ImportUploadView(store: upload)
    }
    .task {
      if store?.state == .idle { await store?.load() }
    }
    .refreshable { await store?.load() }
  }

  @ViewBuilder
  private func content(_ imports: [ImportRecord], store: ImportsStore) -> some View {
    if imports.isEmpty {
      Text("Nothing has been imported yet. Bring in a CSV of transactions or a Sure export with the button at the top.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    } else {
      VStack(spacing: 0) {
        ForEach(Array(imports.enumerated()), id: \.element.id) { index, record in
          if index > 0 { RowRule(inset: .tile) }
          NavigationLink {
            ImportDetailView(imports: store, record: record)
          } label: {
            ImportRecordRow(record: record)
          }
        }
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
    }
  }
}

private struct ImportRecordRow: View {
  @Environment(\.accountNames) private var accountNames
  var record: ImportRecord

  private var detail: String {
    var parts = [ImportText.status(record)]
    if let rows = record.rowsCount, rows > 0 { parts.append(ImportText.rows(rows)) }
    if let id = record.accountID, let name = accountNames[id] { parts.append(name) }
    return parts.joined(separator: " · ")
  }

  var body: some View {
    HStack(spacing: 12) {
      SureSymbol("square.and.arrow.down")
        .foregroundStyle(SureTheme.muted)
        .frame(width: 40, height: 40)
        .background(SureTheme.raised, in: .circle)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(ImportText.kind(record.typeName))
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
        Text(detail)
          .font(SureTheme.small)
          .foregroundStyle(record.status == .failed || record.status == .revertFailed ? SureTheme.negative : SureTheme.muted)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
      }
      Spacer(minLength: 8)
      DisclosureChevron()
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: 68)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

extension ImportUploadStore: Identifiable { }

extension EnvironmentValues {
  /// Nil while no Sure server is connected: imports go to Sure.
  @Entry var importsStore: ImportsStore? = nil
}
