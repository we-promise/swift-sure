import SwiftUI

/// A group of transaction rows, each opening its detail screen.
struct TransactionRows: View {
  var transactions: [FinanceTransaction]
  /// The whole list the rows belong to, so a detail screen can find others
  /// like its transaction.
  var siblings: [FinanceTransaction]
  var showsDate = false
  var flexibleInsets = false
  var selectedID: UUID?
  var select: ((FinanceTransaction) -> Void)?
  @Environment(\.transactionEditing) private var editing
  /// The transaction a new category is being named for.
  @State private var categorizing: FinanceTransaction?

  var body: some View {
    VStack(spacing: 0) {
      ForEach(Array(transactions.enumerated()), id: \.element.id) { index, transaction in
        if index > 0 { RowRule(inset: .tile) }
        Group {
          if let select {
            Button { select(transaction) } label: {
              TransactionRow(transaction: transaction, showsDate: showsDate)
            }
            .background(selectedID == transaction.id ? SureTheme.track : Color.clear)
            .accessibilityAddTraits(selectedID == transaction.id ? .isSelected : [])
          } else {
            NavigationLink {
              TransactionDetailView(transaction: transaction, siblings: siblings)
            } label: {
              if flexibleInsets {
                VStack(spacing: 0) {
                  Spacer(minLength: 0).frame(idealHeight: 0, maxHeight: 8)
                  TransactionRow(transaction: transaction, showsDate: showsDate)
                    .fixedSize(horizontal: false, vertical: true)
                  Spacer(minLength: 0).frame(idealHeight: 0, maxHeight: 8)
                }
                .contentShape(.rect)
              } else {
                TransactionRow(transaction: transaction, showsDate: showsDate)
              }
            }
          }
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityHint("Shows this transaction")
        .contextMenu {
          // Press and hold to re-file a transaction without opening it.
          if let editing, transaction.isEditable {
            Section("Move to category") {
              TransactionCategoryChoices(
                store: editing, transaction: transaction, newCategory: { categorizing = transaction }
              )
            }
          }
        }
      }
    }
    .rowGroup()
    .sheet(item: $categorizing) { transaction in
      NameEntrySheet(title: "New category", action: "Add category") { name in
        guard let editing else { return nil }
        do {
          _ = try await editing.setCategory(try await editing.createCategory(name: name), for: transaction)
          return nil
        } catch {
          let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
          return failure.isCancellation ? nil : failure.message
        }
      }
    }
    .task {
      if let editing, editing.categories.isEmpty { await editing.loadCategories() }
    }
  }
}
