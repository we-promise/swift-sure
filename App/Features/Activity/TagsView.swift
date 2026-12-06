import SwiftUI

/// Every tag on the Sure server, to add, rename and delete.
struct TagsView: View {
  @Environment(\.tagsStore) private var store
  var hasSyncAccess: Bool
  @State private var isAdding = false
  @State private var renaming: TransactionTag?
  @State private var deleting: TransactionTag?
  @State private var actionError: String?

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        if let store {
          if let actionError { Notice(actionError) }
          switch store.state {
          case .idle, .loading:
            LoadingLines(count: 4, label: "Loading tags…", style: .rows)
              .cardSurface()
          case .failed(let message):
            Notice(message, retry: { await store.load() })
          case .loaded(let tags):
            if tags.isEmpty {
              Text("No tags yet. Add one with the plus, then put it on transactions.")
                .font(SureTheme.small)
                .foregroundStyle(SureTheme.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
            } else {
              rows(tags)
            }
          }
        } else {
          SureServerRow(hasSyncAccess: hasSyncAccess, signedOutDetail: "Sign in to tag your transactions.")
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Tags")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if store != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("New tag", systemImage: "plus") { isAdding = true }
        }
      }
    }
    .sheet(isPresented: $isAdding) {
      NameEntrySheet(title: "New tag", action: "Add tag") { name in
        await attempt { _ = try await store?.create(name: name) }
      }
    }
    .sheet(item: $renaming) { tag in
      NameEntrySheet(title: "Rename tag", current: tag.name) { name in
        await attempt { try await store?.rename(tag, to: name) }
      }
    }
    .sheet(item: $deleting) { tag in
      ConfirmSheet(
        title: "Delete “\(tag.name)”?",
        message: "It comes off every transaction that has it. The transactions stay.",
        action: "Delete tag",
        confirm: { delete(tag) }
      )
    }
    .task {
      if store?.state == .idle { await store?.load() }
    }
    .refreshable { await store?.load() }
  }

  private func rows(_ tags: [TransactionTag]) -> some View {
    VStack(spacing: 0) {
      ForEach(Array(tags.enumerated()), id: \.element.id) { index, tag in
        if index > 0 { RowRule(inset: .tile) }
        HStack(spacing: 12) {
          LetterTile(name: tag.name, tint: Tint(name: tag.name), round: true)
          Text(tag.name)
            .font(SureTheme.body)
            .foregroundStyle(SureTheme.text)
            .lineLimit(2)
          Spacer(minLength: 8)
          Menu {
            actions(for: tag)
          } label: {
            Image(systemName: "ellipsis")
              .font(SureTheme.glyph)
              .foregroundStyle(SureTheme.muted)
              .frame(width: 44, height: 44)
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Options for \(tag.name)")
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 68)
        .contentShape(.rect)
        .contextMenu { actions(for: tag) }
      }
    }
    .rowGroup()
  }

  @ViewBuilder
  private func actions(for tag: TransactionTag) -> some View {
    Button("Rename", systemImage: "pencil") { renaming = tag }
    Button("Delete", systemImage: "trash", role: .destructive) { deleting = tag }
  }

  private func delete(_ tag: TransactionTag) {
    Task {
      actionError = await attempt { try await store?.delete(tag) }
    }
  }

  /// Runs a write and returns why it did not go through, or nil.
  private func attempt(_ write: () async throws -> Void) async -> String? {
    actionError = nil
    do {
      try await write()
      return nil
    } catch {
      let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
      return failure.isCancellation ? nil : failure.message
    }
  }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: tags live on Sure.
  @Entry var tagsStore: TagsStore? = nil
}
