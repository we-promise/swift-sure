import SwiftUI

/// Every tag with a tick on the chosen ones, and a way to add another.
/// It only changes the selection; whoever shows it decides when to save.
struct TransactionTagPicker: View {
  var store: TagsStore
  @Binding var selection: Set<UUID>
  /// Tags already on the transaction, shown even if the list cannot load.
  var known: [TransactionTag] = []
  @State private var isAdding = false

  private var tags: [TransactionTag] {
    let loaded = store.tags
    return loaded + known.filter { tag in !loaded.contains { $0.id == tag.id } }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: SureTheme.gap) {
      switch store.state {
      case .idle, .loading:
        LoadingLines(count: 3, label: "Loading tags…", style: .rows)
          .cardSurface()
      case .failed(let message):
        Notice(message, retry: { await store.load() })
        if !known.isEmpty { rows }
      case .loaded:
        if tags.isEmpty {
          Text("No tags yet.")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
            .padding(.horizontal, 4)
        } else {
          rows
        }
      }
      Button {
        isAdding = true
      } label: {
        HStack(spacing: 12) {
          Image(systemName: "plus")
            .font(SureTheme.glyph)
            .foregroundStyle(SureTheme.muted)
            .accessibilityHidden(true)
          Text("New tag")
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .contentShape(.rect)
      }
      .buttonStyle(RowButtonStyle())
      .rowGroup()
    }
    .sheet(isPresented: $isAdding) {
      NameEntrySheet(title: "New tag", action: "Add tag") { name in
        do {
          selection.insert(try await store.create(name: name).id)
          return nil
        } catch {
          let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
          return failure.isCancellation ? nil : failure.message
        }
      }
    }
    .task {
      if store.state == .idle { await store.load() }
    }
  }

  private var rows: some View {
    VStack(spacing: 0) {
      ForEach(Array(tags.enumerated()), id: \.element.id) { index, tag in
        if index > 0 { RowRule(inset: .text) }
        let isOn = selection.contains(tag.id)
        Button {
          if isOn { selection.remove(tag.id) } else { selection.insert(tag.id) }
        } label: {
          HStack(spacing: 12) {
            Text(tag.name)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if isOn {
              Image(systemName: "checkmark")
                .font(SureTheme.glyph)
                .foregroundStyle(SureTheme.text)
                .accessibilityHidden(true)
            }
          }
          .padding(.horizontal, 16)
          .frame(minHeight: 56)
          .contentShape(.rect)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
      }
    }
    .rowGroup()
  }
}

extension FinanceTransaction {
  /// The tags on the transaction, where Sure gave their identifiers.
  var knownTags: [TransactionTag] {
    zip(detail.tagIDs, detail.tags).map { TransactionTag(id: $0, name: $1) }
  }
}
