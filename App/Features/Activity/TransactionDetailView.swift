import SwiftUI

/// Everything known about one transaction, and the others like it.
struct TransactionDetailView: View {
  @Environment(\.receiptStore) private var receipts
  @Environment(\.receiptActivity) private var activity
  @Environment(\.accountNames) private var accountNames
  @Environment(\.transactionEditing) private var editing
  @Environment(\.dismiss) private var dismiss
  private let embedded: Bool
  /// The transaction as the list had it when the row was opened.
  private var original: FinanceTransaction
  /// The list the transaction was opened from, to find others like it.
  var siblings: [FinanceTransaction]
  /// The transaction as the server has it since the last change made here.
  @State private var changed: FinanceTransaction?
  @State private var isEditing = false
  @State private var categoryError: String?
  @State private var isNamingCategory = false
  @State private var isPickingMerchant = false
  @State private var isPickingTags = false

  init(transaction: FinanceTransaction, siblings: [FinanceTransaction], embedded: Bool = false) {
    self.embedded = embedded
    original = transaction
    self.siblings = siblings
  }

  private var transaction: FinanceTransaction { embedded ? original : (changed ?? original) }

  /// Nil when this transaction cannot be changed from here.
  private var editor: TransactionEditingStore? { transaction.isEditable ? editing : nil }

  var body: some View {
    let others = TransactionFacts.others(like: transaction, in: siblings)
    ScrollView {
      VStack(alignment: .leading, spacing: SureTheme.gap) {
        summary
        facts
        if let receipts, let key = activity?.link(for: transaction) {
          let linked = receipts.receipts.filter { $0.filing == key }
          if !linked.isEmpty {
            SectionHeading("Receipts")
            ReceiptRows(store: receipts, rows: linked.map { ReceiptInbox.Row($0, review: receipts.review) })
          }
        }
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
      .padding(.horizontal, embedded ? 0 : SureTheme.margin)
      .padding(.bottom, SureTheme.gap)
    }
    .screenBackground()
    .modifier(TransactionDetailTitle(embedded: embedded))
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
          case .deleted:
            if !embedded { dismiss() }
          }
        }
      }
    }
    .sheet(isPresented: $isNamingCategory) {
      NameEntrySheet(title: "New category", action: "Add category", save: addCategory)
    }
    .sheet(isPresented: $isPickingMerchant) {
      if let editor {
        TransactionMerchantSheet(editing: editor, transaction: transaction) { changed = $0 }
      }
    }
    .sheet(isPresented: $isPickingTags) {
      if let editor, let tags = editor.tagsStore {
        TransactionTagsSheet(editing: editor, tags: tags, transaction: transaction) { changed = $0 }
      }
    }
    .task {
      if activity?.link(for: transaction) != nil { await receipts?.load() }
    }
    .task {
      if let editor, editor.categories.isEmpty { await editor.loadCategories() }
    }
  }

  /// Adds a category and files this transaction under it. Returns why it did
  /// not go through, or nil.
  private func addCategory(named name: String) async -> String? {
    guard let editor else { return nil }
    do {
      let category = try await editor.createCategory(name: name)
      changed = try await editor.setCategory(category, for: transaction)
      categoryError = nil
      return nil
    } catch {
      let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
      return failure.isCancellation ? nil : failure.message
    }
  }

  private var summary: some View {
    let tint = Tint(name: transaction.category)
    return VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top, spacing: 12) {
        MerchantLogoTile(
          symbol: transaction.symbol, tint: tint,
          url: transaction.detail.source == .sure ? transaction.detail.merchantLogoURL : nil
        )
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
      transaction: transaction, accountName: accountNames[transaction.accountID], isEditable: editor != nil
    ).facts
    return VStack(spacing: 14) {
      ForEach(Array(facts.enumerated()), id: \.element.id) { index, fact in
        if index > 0 { RowRule() }
        if fact.isCategory, let editor {
          Menu {
            TransactionCategoryChoices(
              store: editor, transaction: transaction,
              moved: { changed = $0; categoryError = nil },
              failed: { categoryError = $0 },
              newCategory: { isNamingCategory = true }
            )
          } label: {
            factRow(fact, isMenu: true)
          }
          .buttonStyle(.plain)
          .accessibilityHint("Moves this transaction to another category")
        } else if fact.isMerchant, editor != nil {
          Button {
            isPickingMerchant = true
          } label: {
            factRow(fact, isMenu: true)
          }
          .buttonStyle(.plain)
          .accessibilityHint("Sets who this transaction was with")
        } else if fact.isTags, editor?.tagsStore != nil {
          Button {
            isPickingTags = true
          } label: {
            factRow(fact, isMenu: true)
          }
          .buttonStyle(.plain)
          .accessibilityHint("Changes the tags on this transaction")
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
        .lineLimit(nil)
        .fixedSize(horizontal: false, vertical: true)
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

private struct TransactionDetailTitle: ViewModifier {
  let embedded: Bool

  func body(content: Content) -> some View {
    if embedded {
      content
    } else {
      content.navigationTitle("Transaction")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
  }
}
