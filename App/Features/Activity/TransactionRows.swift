import SwiftUI

/// A group of transaction rows, each opening its detail screen.
struct TransactionRows: View {
  var transactions: [FinanceTransaction]
  /// The whole list the rows belong to, so a detail screen can find others
  /// like its transaction.
  var siblings: [FinanceTransaction]
  var showsDate = false
  @Environment(\.transactionEditing) private var editing

  var body: some View {
    VStack(spacing: 0) {
      ForEach(Array(transactions.enumerated()), id: \.element.id) { index, transaction in
        if index > 0 { RowRule(inset: .tile) }
        NavigationLink {
          TransactionDetailView(transaction: transaction, siblings: siblings)
        } label: {
          TransactionRow(transaction: transaction, showsDate: showsDate)
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityHint("Shows this transaction")
        .contextMenu {
          // Press and hold to re-file a transaction without opening it.
          if let editing, transaction.isEditable, !editing.categories.isEmpty {
            Section("Move to category") {
              TransactionCategoryChoices(store: editing, transaction: transaction)
            }
          }
        }
      }
    }
    .rowGroup()
    .task {
      if let editing, editing.categories.isEmpty { await editing.loadCategories() }
    }
  }
}
