import SwiftUI

/// Sets the merchant on one transaction, from its detail screen. Picking one
/// saves it straight away.
struct TransactionMerchantSheet: View {
  var editing: TransactionEditingStore
  var transaction: FinanceTransaction
  /// Called with the transaction as the server now has it.
  var saved: (FinanceTransaction) -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var isWorking = false
  @State private var errorMessage: String?

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: SureTheme.gap) {
          if let errorMessage { Notice(errorMessage) }
          TransactionMerchantPicker(store: editing, currentID: transaction.detail.merchantID, pick: pick)
            .disabled(isWorking)
        }
        .frame(maxWidth: 640, alignment: .leading)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, SureTheme.margin)
        .padding(.vertical, SureTheme.gap)
      }
      .scrollDismissesKeyboard(.interactively)
      .screenBackground()
      .navigationTitle("Merchant")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .interactiveDismissDisabled(isWorking)
    }
  }

  private func pick(_ merchant: TransactionMerchant) {
    errorMessage = nil
    isWorking = true
    Task {
      defer { isWorking = false }
      do {
        saved(try await editing.setMerchant(merchant, for: transaction))
        dismiss()
      } catch {
        let failure = (error as? TransactionEditingFailure) ?? TransactionEditingFailure(error)
        if !failure.isCancellation { errorMessage = failure.message }
      }
    }
  }
}
