import SwiftUI

/// Changes the tags on one transaction, from its detail screen.
struct TransactionTagsSheet: View {
  var editing: TransactionEditingStore
  var tags: TagsStore
  var transaction: FinanceTransaction
  /// Called with the transaction as the server now has it.
  var saved: (FinanceTransaction) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var selection: Set<UUID>
  @State private var isWorking = false
  @State private var errorMessage: String?

  init(
    editing: TransactionEditingStore, tags: TagsStore, transaction: FinanceTransaction,
    saved: @escaping (FinanceTransaction) -> Void
  ) {
    self.editing = editing
    self.tags = tags
    self.transaction = transaction
    self.saved = saved
    _selection = State(initialValue: Set(transaction.detail.tagIDs))
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if let errorMessage { Notice(errorMessage) }
          TransactionTagPicker(store: tags, selection: $selection, known: transaction.knownTags)
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .screenBackground()
      .navigationTitle("Tags")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(isWorking ? "Saving…" : "Save", action: save)
            .disabled(isWorking)
        }
      }
      .interactiveDismissDisabled(isWorking)
    }
  }

  private func save() {
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      do {
        // Sorted, so the same choice always sends the same list.
        saved(try await editing.setTags(selection.sorted { $0.uuidString < $1.uuidString }, for: transaction))
        dismiss()
      } catch {
        let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
        if !failure.isCancellation { errorMessage = failure.message }
      }
    }
  }
}
