import SwiftUI

/// One import: where it stands, how many rows Sure read, and the rows
/// themselves with what is wrong with each.
struct ImportDetailView: View {
  @Environment(\.accountNames) private var accountNames
  @State private var store: ImportDetailStore
  private var record: ImportRecord

  init(imports: ImportsStore, record: ImportRecord) {
    self.record = record
    _store = State(initialValue: imports.makeDetail(for: record))
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        switch store.state {
        case .idle, .loading:
          LoadingLines(count: 4, label: "Loading import…")
            .cardSurface()
        case .failed(let message):
          Notice(message, retry: { await store.load() })
        case .loaded(let detail):
          summary(detail)
          rows
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle(ImportText.kind(record.typeName))
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .task {
      if store.state == .idle { await store.load() }
    }
    .refreshable { await store.load() }
  }

  @ViewBuilder
  private func summary(_ detail: ImportDetail) -> some View {
    VStack(spacing: 14) {
      FigureRow(
        label: "Status", value: ImportText.status(detail.record),
        valueColor: detail.record.status == .failed || detail.record.status == .revertFailed
          ? SureTheme.negative : SureTheme.text,
        isAmount: false
      )
      RowRule()
      FigureRow(label: "Started", value: detail.record.createdAt.formatted(date: .abbreviated, time: .shortened), isAmount: false)
      if let id = detail.record.accountID, let name = accountNames[id] {
        RowRule()
        FigureRow(label: "Into", value: name, isAmount: false)
      }
      RowRule()
      FigureRow(label: "Rows read", value: String(detail.stats.rows), isAmount: false)
      RowRule()
      FigureRow(label: "Ready to import", value: String(detail.stats.validRows), isAmount: false)
      if detail.stats.invalidRows > 0 {
        RowRule()
        FigureRow(label: "With a problem", value: String(detail.stats.invalidRows), valueColor: SureTheme.negative, isAmount: false)
      }
      if detail.stats.unassignedMappings > 0 {
        RowRule()
        FigureRow(label: "Values not matched yet", value: String(detail.stats.unassignedMappings), isAmount: false)
      }
    }
    .cardSurface()
    if let error = detail.record.error, !error.isEmpty {
      Notice(error)
    }
    if detail.record.status == .pending {
      Text("This import hasn’t been started. Finish it in Sure on the web.")
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .padding(.horizontal, 4)
    }
  }

  @ViewBuilder
  private var rows: some View {
    if !store.rows.isEmpty {
      SectionHeading(title: "Rows") {
        if let total = store.rowsTotal, total > store.rows.count {
          Text("\(store.rows.count) of \(total)")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .monospacedDigit()
        }
      }
      VStack(spacing: 0) {
        ForEach(Array(store.rows.enumerated()), id: \.element.id) { index, row in
          if index > 0 { RowRule(inset: .text) }
          ImportRowView(row: row)
        }
      }
      .rowGroup()
    } else if store.isLoadingRows {
      LoadingLines(count: 3, label: "Loading rows…", style: .rows)
        .cardSurface()
    }
    if let error = store.rowsError {
      Notice(error, retry: { await store.loadMoreRows() })
    } else if store.hasMoreRows {
      Button(store.isLoadingRows ? "Loading…" : "Show more rows") {
        Task { await store.loadMoreRows() }
      }
      .buttonStyle(SheetButtonStyle(fill: SureTheme.raised, ink: SureTheme.text))
      .disabled(store.isLoadingRows)
    }
  }
}

private struct ImportRowView: View {
  var row: ImportRow

  private var title: String {
    row.name?.isEmpty == false ? row.name! : String(localized: "Row \(row.number)")
  }

  private var detail: String {
    [String(localized: "Row \(row.number)"), row.date, row.account, row.category]
      .compactMap { $0?.isEmpty == false ? $0 : nil }
      .joined(separator: " · ")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      NameAmount {
        Text(title)
          .font(SureTheme.body)
          .foregroundStyle(SureTheme.text)
          .lineLimit(1)
      } amount: {
        // The file's own text for the amount; nothing is worked out from it.
        Text([row.amount, row.currency].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " "))
          .font(SureTheme.body)
          .monospacedDigit()
          .foregroundStyle(SureTheme.text)
      }
      Text(detail)
        .font(SureTheme.small)
        .foregroundStyle(SureTheme.muted)
        .lineLimit(2)
      ForEach(row.errors, id: \.self) { error in
        Text(error)
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.negative)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}
