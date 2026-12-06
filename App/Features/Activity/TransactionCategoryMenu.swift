import SwiftUI

/// One button per category, with a tick on the current one, for a menu or a
/// context menu. Picking one moves the transaction straight away.
struct TransactionCategoryChoices: View {
  var store: TransactionEditingStore
  var transaction: FinanceTransaction
  /// Called with the transaction as the server now has it.
  var moved: (FinanceTransaction) -> Void = { _ in }
  /// Called when a move did not go through, with why.
  var failed: (String) -> Void = { _ in }
  /// Asks for a name for a new category. Nil where there is nowhere to ask.
  var newCategory: (() -> Void)? = nil

  var body: some View {
    ForEach(store.categories) { category in
      Button {
        Task {
          do {
            moved(try await store.setCategory(category, for: transaction))
          } catch {
            let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
            if !failure.isCancellation { failed(failure.message) }
          }
        }
      } label: {
        if category.id == transaction.detail.categoryID {
          Label(category.name, systemImage: "checkmark")
        } else {
          Text(category.name)
        }
      }
    }
    if let newCategory {
      Divider()
      Button("New category…", systemImage: "plus", action: newCategory)
    }
  }
}

extension FinanceTransaction {
  /// Only what a Sure server holds can be changed. Apple Wallet's records are
  /// Wallet's own.
  var isEditable: Bool { detail.source == .sure }
}

extension EnvironmentValues {
  /// Nil while no Sure server is connected: there is nothing to write to.
  @Entry var transactionEditing: TransactionEditingStore? = nil
}
