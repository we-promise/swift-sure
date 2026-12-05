import SwiftUI

/// Everything known about one transaction, and the others like it.
struct TransactionDetailView: View {
  @Environment(\.accountNames) private var accountNames
  @Environment(\.transactionEditing) private var editing
  @Environment(\.dismiss) private var dismiss
  /// The transaction as the list had it when the row was opened.
  private var original: FinanceTransaction
  /// The list the transaction was opened from, to find others like it.
  var siblings: [FinanceTransaction]
  /// The transaction as the server has it since the last change made here.
  @State private var changed: FinanceTransaction?
  @State private var isEditing = false
  @State private var categoryError: String?

  init(transaction: FinanceTransaction, siblings: [FinanceTransaction]) {
    original = transaction
    self.siblings = siblings
  }

  private var transaction: FinanceTransaction { changed ?? original }

  /// Nil when this transaction cannot be changed from here.
  private var editor: TransactionEditingStore? { transaction.isEditable ? editing : nil }

  var body: some View {
    let others = TransactionFacts.others(like: transaction, in: siblings)
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        facts
        if let categoryError { Notice(categoryError) }
        if let notes = transaction.detail.notes {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Notes")
            Text(notes)
              .font(SureTheme.body)
              .foregroundStyle(SureTheme.text)
              .textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading)
              .cardSurface()
          }
        }
        if !others.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Also at \(transaction.merchant)")
            TransactionRows(transactions: others, siblings: siblings, showsDate: true)
          }
        }
      }
      .frame(maxWidth: 640, alignment: .leading)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .navigationTitle("Transaction")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if editor != nil {
        ToolbarItem(placement: .primaryAction) {
          Button("Edit", systemImage: "pencil") { isEditing = true }
        }
      }
    }
    .sheet(isPresented: $isEditing) {
      if let editor {
        TransactionEditorView(store: editor, target: .existing(transaction)) { outcome in
          switch outcome {
          case .saved(let saved): changed = saved
          case .deleted: dismiss()
          }
        }
      }
    }
    .task {
      if let editor, editor.categories.isEmpty { await editor.loadCategories() }
    }
  }

  private var summary: some View {
    let tint = Tint(name: transaction.category)
    return VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        SureSymbol(transaction.symbol)
          .foregroundStyle(tint.ink)
          .frame(width: 40, height: 40)
          .background(tint.background, in: .rect(cornerRadius: SureTheme.tileRadius))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(transaction.merchant)
            .font(SureTheme.bodyStrong)
            .foregroundStyle(SureTheme.text)
            .textSelection(.enabled)
          Text(transaction.kind == .income ? "Money in" : "Money out")
            .font(SureTheme.small)
            .foregroundStyle(SureTheme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      MoneyText(
        amount: transaction.displayAmount,
        color: transaction.kind == .income ? SureTheme.positive : SureTheme.text
      )
      if transaction.detail.isPending {
        Text("Pending. The amount can still change until it settles.")
          .font(SureTheme.small)
          .foregroundStyle(SureTheme.muted)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .cardSurface()
  }

  private var facts: some View {
    let facts = TransactionFacts(
      transaction: transaction, accountName: accountNames[transaction.accountID]
    ).facts
    return VStack(spacing: 14) {
      ForEach(Array(facts.enumerated()), id: \.element.id) { index, fact in
        if index > 0 { RowRule() }
        if fact.isCategory, let editor, !editor.categories.isEmpty {
          Menu {
            TransactionCategoryChoices(
              store: editor, transaction: transaction,
              moved: { changed = $0; categoryError = nil },
              failed: { categoryError = $0 }
            )
          } label: {
            factRow(fact, isMenu: true)
          }
          .buttonStyle(.plain)
          .accessibilityHint("Moves this transaction to another category")
        } else {
          factRow(fact)
        }
      }
    }
    .cardSurface()
  }

  /// A label with its value. A long value wraps under the label's line
  /// instead of squeezing it.
  private func factRow(_ fact: TransactionFacts.Fact, isMenu: Bool = false) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 16) {
      Text(fact.label)
        .font(SureTheme.body)
        .foregroundStyle(SureTheme.muted)
      Spacer(minLength: 0)
      Text(fact.value)
        .font(SureTheme.bodyStrong)
        .foregroundStyle(SureTheme.text)
        .multilineTextAlignment(.trailing)
        .textSelection(.enabled)
      if isMenu {
        Image(systemName: "chevron.up.chevron.down")
          .font(SureTheme.glyphSmall)
          .foregroundStyle(SureTheme.muted)
          .accessibilityHidden(true)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

extension EnvironmentValues {
  /// Every account the app knows by identifier, for a transaction that
  /// carries only its account's identifier.
  @Entry var accountNames: [UUID: String] = [:]
}
